public errordomain Glyph.TerminalError {
    NOT_A_TTY,
    FAILED,
}

/**
 * Owns the controlling terminal: raw mode, alternate screen, size and input.
 */
public class Glyph.Terminal : Object {
    private Device device;
    private uint flush_source = 0;
    private InputParser parser = new InputParser();

    // how long to wait for the rest of an escape sequence before taking ESC as the Escape key
    private const uint ESCAPE_TIMEOUT_MS = 50;

    // kitty keyboard protocol with "disambiguate escape codes" and "report event types",
    // SGR mouse with any-event tracking, bracketed paste and focus reporting; terminals
    // ignore what they do not support
    private const string ENABLE_INPUT = "\x1b[>3u\x1b[?1000h\x1b[?1003h\x1b[?1006h\x1b[?2004h\x1b[?1004h";

    // kitty keyboard flags, DECRQM for synchronized output (2026) and grapheme clusters (2027),
    // XTVERSION, and the cursor position after printing a joined emoji on the second row,
    // which shows whether the terminal clusters graphemes without mode 2027; followed by
    // primary device attributes which every terminal answers, so its reply marks the end
    private const string QUERIES =
        "\x1b[?u\x1b[?2026$p\x1b[?2027$p\x1b[>0q" +
        "\x1b[2;1H" +
        GRAPHEME_PROBE +
        "\x1b[6n\x1b[2K" +
        "\x1b[c";

    // man, woman and girl joined into one family emoji: 2 cells as a cluster, 6 otherwise
    private const string GRAPHEME_PROBE = "\xf0\x9f\x91\xa8\xe2\x80\x8d\xf0\x9f\x91\xa9\xe2\x80\x8d\xf0\x9f\x91\xa7";

    // how long to wait for the device attributes reply before giving up on detection
    private const uint DETECTION_TIMEOUT_MS = 1000;

    private uint detection_source = 0;

    private const string DISABLE_INPUT = "\x1b[?1004l\x1b[?2004l\x1b[?1006l\x1b[?1003l\x1b[?1000l\x1b[<u";

    public int columns { get; private set; default = 80; }
    public int rows { get; private set; default = 24; }
    public bool active { get; private set; }

    /**
     * Whether the terminal window has focus, for terminals that report it.
     */
    public bool focused { get; private set; default = true; }

    /**
     * Whether capability detection finished, either because the terminal answered
     * or it did not within a second. Capability properties are false until then.
     */
    public bool detected { get; private set; }

    /**
     * Whether the terminal implements the kitty keyboard protocol.
     */
    public bool kitty_keyboard { get; private set; }

    /**
     * Whether the terminal supports synchronized output (mode 2026).
     */
    public bool synchronized_output { get; private set; }

    /**
     * Whether the terminal segments grapheme clusters, either through mode 2027,
     * which Glyph turns on when supported, or on its own. Glyph measures text the
     * same way.
     */
    public bool grapheme_clusters { get; private set; }

    // whether Glyph turned mode 2027 on, so it is turned off again in `leave()`
    private bool enabled_graphemes = false;

    /**
     * Name and version as reported through XTVERSION, such as `kitty(0.35.2)`.
     */
    public string? program { get; private set; }

    public signal void resized();

    /**
     * Emitted on SIGINT while the terminal is active. Without a handler the
     * terminal is restored and the process exits through the signal's default action.
     */
    public signal void interrupted();

    /**
     * Emitted on SIGTERM while the terminal is active. Without a handler the
     * terminal is restored and the process exits through the signal's default action.
     */
    public signal void terminated();

    /**
     * Emitted on SIGHUP while the terminal is active, usually because it was closed.
     * Without a handler the terminal is restored and the process exits through
     * the signal's default action.
     */
    public signal void hung_up();

    /**
     * Emitted for key presses and repeats.
     */
    public signal void key_pressed(KeyEvent event);

    /**
     * Emitted for key releases, only on terminals implementing the kitty keyboard protocol.
     */
    public signal void key_released(KeyEvent event);

    public signal void mouse_event(MouseEvent event);

    /**
     * Emitted with the pasted text when the terminal supports bracketed paste.
     */
    public signal void pasted(string text);

    construct {
        device = new TtyDevice(this);
    }

    // called by subclasses from their `construct` block
    internal void set_device(Device device) {
        this.device = device;
    }

    /**
     * Switches to raw mode and the alternate screen and starts listening for input.
     */
    public void enter() throws TerminalError {
        if (active) return;

        device.open();
        active = true;
        write("\x1b[?1049h\x1b[?25l\x1b[2J" + ENABLE_INPUT);
        if (enabled_graphemes) write("\x1b[?2027h");

        if (!detected) {
            write(QUERIES);
            detection_source = Timeout.add(DETECTION_TIMEOUT_MS, () => {
                detection_source = 0;
                detected = true;
                return Source.REMOVE;
            });
        }
    }

    /**
     * Restores the terminal to the state it was in before [method@Terminal.enter].
     */
    public void leave() {
        if (!active) return;

        if (flush_source > 0) Source.remove(flush_source);
        if (detection_source > 0) Source.remove(detection_source);
        flush_source = detection_source = 0;
        parser.reset();

        if (enabled_graphemes) write("\x1b[?2027l");
        write(DISABLE_INPUT + "\x1b[0m\x1b[?25h\x1b[?1049l");
        device.close();
        active = false;
    }

    /**
     * Number of cells `text` takes on this terminal.
     */
    public int display_width(string text) {
        return text_width(text, grapheme_clusters);
    }

    public void write(string data) {
        device.write(data);
    }

    internal void set_size(int columns, int rows) {
        if (columns == this.columns && rows == this.rows) return;

        this.columns = columns;
        this.rows = rows;
        resized();
    }

    /**
     * Parses `data` as input. With `complete` false, a trailing incomplete escape
     * sequence waits for more input until the escape timeout.
     */
    internal void receive(uint8[] data, bool complete) {
        if (flush_source > 0) {
            Source.remove(flush_source);
            flush_source = 0;
        }

        dispatch(parser.feed(data));
        if (!parser.needs_flush) return;

        if (complete) {
            dispatch(parser.flush());
            return;
        }

        flush_source = Timeout.add(ESCAPE_TIMEOUT_MS, () => {
            flush_source = 0;
            dispatch(parser.flush());
            return Source.REMOVE;
        });
    }

    private void dispatch(GenericArray<Object> events) {
        foreach (var event in events) {
            if (event is KeyEvent) {
                var key = (KeyEvent)event;
                if (key.action == KeyAction.RELEASE) {
                    key_released(key);
                } else {
                    key_pressed(key);
                }
            } else if (event is MouseEvent) {
                mouse_event((MouseEvent)event);
            } else if (event is InputParser.Paste) {
                pasted(((InputParser.Paste)event).text);
            } else if (event is InputParser.Focus) {
                focused = ((InputParser.Focus)event).focused;
            } else if (event is InputParser.Reply) {
                handle_reply((InputParser.Reply)event);
            }
        }
    }

    private void handle_reply(InputParser.Reply reply) {
        switch (reply.kind) {
            case InputParser.ReplyKind.KITTY_KEYBOARD:
                kitty_keyboard = true;
                break;
            case InputParser.ReplyKind.MODE:
                // 1 set, 2 reset, 3 permanently set; 0 unknown and 4 permanently reset
                var supported = reply.value >= 1 && reply.value <= 3;
                if (reply.mode == 2026) synchronized_output = supported;
                if (reply.mode == 2027) {
                    // 2 is supported but off
                    if (reply.value == 2 && active) {
                        write("\x1b[?2027h");
                        enabled_graphemes = true;
                    }
                    grapheme_clusters = grapheme_clusters || supported;
                }
                break;
            case InputParser.ReplyKind.CURSOR_POSITION:
                // the probe starts in column 1, so a cluster advanced to column 3
                if (reply.mode == 2 && reply.value == 3)
                    grapheme_clusters = true;
                break;
            case InputParser.ReplyKind.VERSION:
                program = reply.text;
                break;
            case InputParser.ReplyKind.DEVICE_ATTRIBUTES:
                if (detection_source > 0) Source.remove(detection_source);
                detection_source = 0;
                detected = true;
                break;
        }
    }

    public override void dispose() {
        leave();
        base.dispose();
    }
}

/**
 * Where a [class@Terminal] reads input from and writes output to. Kept out of
 * the class hierarchy so these hooks do not become part of the public API.
 */
internal abstract class Glyph.Device {
    protected unowned Terminal terminal;

    protected Device(Terminal terminal) {
        this.terminal = terminal;
    }

    public abstract void open() throws TerminalError;
    public abstract void close();
    public abstract void write(string data);
}
