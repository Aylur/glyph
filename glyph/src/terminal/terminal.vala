public errordomain Glyph.TerminalError {
    NOT_A_TTY,
    FAILED,
}

/**
 * The terminal an application draws on and gets input from, by default the
 * controlling terminal.
 */
public class Glyph.Terminal : Object {
    private Device device;
    private uint flush_source = 0;
    private InputParser parser = new InputParser();
    private FrameClock _frame_clock = new FrameClock();

    // whether Glyph turned mode 2027 on, so it is turned off again in `leave()`
    private bool enabled_graphemes = false;

    // how long to wait for the rest of an escape sequence before taking ESC as the Escape key
    private const uint ESCAPE_TIMEOUT_MS = 50;

    // kitty keyboard protocol with "disambiguate escape codes" and "report event types",
    // bracketed paste and focus reporting; terminals ignore what they do not support
    private const string ENABLE_INPUT = "\x1b[>3u\x1b[?2004h\x1b[?1004h";

    // SGR mouse with any-event tracking
    private const string ENABLE_MOUSE = "\x1b[?1000h\x1b[?1003h\x1b[?1006h";

    // whether `enter()` switched to the alternate screen
    private bool fullscreen = false;

    // kitty keyboard flags, DECRQM for synchronized output (2026) and grapheme clusters (2027),
    // XTVERSION, images through Unicode placeholders in the kitty graphics protocol, and the
    // foreground, background and 16 palette colors, followed by primary device attributes
    // which every terminal answers, so its reply marks the end
    private const string QUERIES =
        "\x1b[?u\x1b[?2026$p\x1b[?2027$p\x1b[>0q" +
        "\x1b_Ga=q,i=31,e=T,U=1\x1b\\" +
        "\x1b]10;?\x1b\\\x1b]11;?\x1b\\" +
        "\x1b]4;0;?\x1b\\\x1b]4;1;?\x1b\\\x1b]4;2;?\x1b\\\x1b]4;3;?\x1b\\" +
        "\x1b]4;4;?\x1b\\\x1b]4;5;?\x1b\\\x1b]4;6;?\x1b\\\x1b]4;7;?\x1b\\" +
        "\x1b]4;8;?\x1b\\\x1b]4;9;?\x1b\\\x1b]4;10;?\x1b\\\x1b]4;11;?\x1b\\" +
        "\x1b]4;12;?\x1b\\\x1b]4;13;?\x1b\\\x1b]4;14;?\x1b\\\x1b]4;15;?\x1b\\" +
        "\x1b[c";

    // Terminals without mode 2027 may still cluster graphemes on their own, which only shows
    // in how far the cursor advances over 👨‍👩‍👧 (👨 U+200D 👩 U+200D 👧): 2 cells as a cluster
    // and 6 otherwise. It is printed at the start of the cursor's row, which is erased again
    // and redrawn, with the cursor saved and restored around it, since an inline root does
    // not know where on screen it is; another device attributes query marks the end.
    private const string GRAPHEME_PROBE =
        "\x1b" + "7\r" + "👨\u200d👩\u200d👧" + "\x1b[6n\r\x1b[2K\x1b" + "8\x1b[c";

    private bool probing = false;

    // assumed when the terminal does not report its size in pixels
    internal const double DEFAULT_CELL_WIDTH = 10;
    internal const double DEFAULT_CELL_HEIGHT = 20;

    // the size of a cell in pixels
    internal double cell_width { get; private set; default = DEFAULT_CELL_WIDTH; }
    internal double cell_height { get; private set; default = DEFAULT_CELL_HEIGHT; }

    internal Graphics graphics { get; private set; }

    // whether the alternate screen is shown
    internal bool alternate {
        get { return active && fullscreen; }
    }

    // the 16 theme colors, null until the terminal reports them
    private RgbColor?[] palette = new RgbColor?[16];

    // how long to wait for the device attributes reply before giving up on detection
    private const uint DETECTION_TIMEOUT_MS = 1000;

    private uint detection_source = 0;

    private const string DISABLE_INPUT = "\x1b[?1004l\x1b[?2004l\x1b[?1006l\x1b[?1003l\x1b[?1000l\x1b[<u";

    public int columns { get; private set; default = 80; }
    public int rows { get; private set; default = 24; }
    public bool active { get; private set; }

    /**
     * Whether the terminal window has focus. True on terminals that do not report it.
     */
    public bool focused { get; private set; default = true; }

    /**
     * Whether capability detection finished, either because the terminal answered or
     * because it did not within a second. Until then these are false:
     *
     *  - [property@Terminal:kitty-keyboard]
     *  - [property@Terminal:synchronized-output]
     *  - [property@Terminal:grapheme-clusters]
     *  - [property@Terminal:kitty-graphics]
     */
    public bool detected { get; private set; }

    /**
     * Whether the terminal supports the kitty keyboard protocol.
     */
    public bool kitty_keyboard { get; private set; }

    /**
     * Whether the terminal supports synchronized output (mode 2026).
     */
    public bool synchronized_output { get; private set; }

    /**
     * Whether the terminal segments grapheme clusters, either on its own or through
     * mode 2027, which Glyph turns on when supported. Glyph measures text the same way.
     */
    public bool grapheme_clusters { get; private set; }

    /**
     * Whether the terminal supports Unicode placeholders of the kitty graphics
     * protocol, which [class@Image] uses to show pixels.
     */
    public bool kitty_graphics { get; private set; }

    /**
     * The name and version the terminal reports through XTVERSION, such as
     * `kitty(0.35.2)`.
     */
    public string? program { get; private set; }

    /**
     * The colors the terminal can show. Set it to override the detection, which uses
     * these environment variables:
     *
     *  - `NO_COLOR`
     *  - `COLORTERM`
     *  - `TERM`
     *  - `TERM_PROGRAM`
     */
    public ColorProfile color_profile { get; set; default = TRUE_COLOR; }

    /**
     * The default background color, null until the terminal reports it.
     */
    public RgbColor? background_color { get; private set; }

    /**
     * The default text color, null until the terminal reports it.
     */
    public RgbColor? foreground_color { get; private set; }

    /**
     * Whether the background is dark. True until the terminal reports its background.
     */
    public bool dark_background { get; private set; default = true; }

    /**
     * Emitted when the terminal reports one of its 16 theme colors, see
     * [method@Terminal.get_palette_color].
     */
    public signal void palette_changed();

    /**
     * Paces the frames drawn on this terminal.
     */
    public FrameClock frame_clock {
        get { return _frame_clock; }
    }

    public signal void resized();

    /**
     * Emitted on SIGINT while the terminal is active. Without a handler the terminal is
     * restored and the signal ends the process.
     */
    public signal void interrupted();

    /**
     * Emitted on SIGTERM while the terminal is active. Without a handler the terminal
     * is restored and the signal ends the process.
     */
    public signal void terminated();

    /**
     * Emitted on SIGHUP while the terminal is active, usually because its window was
     * closed. Without a handler the terminal is restored and the signal ends the
     * process.
     */
    public signal void hung_up();

    /**
     * Emitted for key presses and repeats.
     */
    internal signal void key_pressed(KeyEvent event);

    /**
     * Emitted for key releases, only on terminals that support the kitty keyboard
     * protocol.
     */
    internal signal void key_released(KeyEvent event);

    internal signal void mouse_event(MouseEvent event);

    /**
     * Emitted with the pasted text, only on terminals that support bracketed paste.
     */
    internal signal void pasted(string text);

    construct {
        graphics = new Graphics(this);
        var tty = new TtyDevice(this);
        device = tty;
        // known before entering, for output that never enters, see `print()`
        tty.update_size();
        color_profile = detect_color_profile(
            Environment.get_variable("NO_COLOR"),
            Environment.get_variable("COLORTERM"),
            Environment.get_variable("TERM"),
            Environment.get_variable("TERM_PROGRAM")
        );
    }

    // called by subclasses from their `construct` block
    internal void set_device(Device device) {
        this.device = device;
    }

    /**
     * Whether something else is using the terminal, see [method@Terminal.suspend].
     */
    public bool suspended { get; private set; }

    // the root to present on `resume()`, which clears this when it closes
    internal unowned Root? waiting = null;

    /**
     * Restores the terminal so that something else can use it, such as an editor, until
     * [method@Terminal.resume]. The root on screen is presented again then, or the one
     * presented in the meantime.
     *
     * SIGINT is ignored while suspended, since Ctrl+C is meant for the program using the
     * terminal.
     */
    public void suspend() throws TerminalError {
        if (suspended) throw new TerminalError.FAILED("the terminal is already suspended");

        suspended = true;
        leave();
        device.suspend();
    }

    /**
     * Takes the terminal back after [method@Terminal.suspend]. Does nothing when it is
     * not suspended.
     */
    public void resume() {
        if (!suspended) return;

        device.resume();
        suspended = false;

        var root = waiting;
        waiting = null;
        try {
            root?.present();
        } catch (TerminalError error) {
            warning("presenting %s again: %s", root.get_type().name(), error.message);
        }
    }

    /**
     * Emitted at the start of [method@Terminal.leave], while the terminal still accepts
     * output.
     */
    internal signal void leaving();

    /**
     * Switches to raw mode and starts listening for input. With `fullscreen` it also
     * switches to the alternate screen and enables mouse reporting, since mouse
     * positions only match a frame that starts at the top left.
     */
    internal void enter(bool fullscreen) throws TerminalError {
        if (active) return;

        device.open();
        active = true;
        this.fullscreen = fullscreen;
        device.set_restore(restore_sequence());
        write((fullscreen ? "\x1b[?1049h" + ENABLE_MOUSE : "") + "\x1b[?25l" + ENABLE_INPUT);
        if (enabled_graphemes) write("\x1b[?2027h");

        if (!detected) {
            write(QUERIES);
            await_detection();
        }
    }

    // gives up on detection when the reply does not come in time
    private void await_detection() {
        if (detection_source > 0) Source.remove(detection_source);
        detection_source = Timeout.add(DETECTION_TIMEOUT_MS, () => {
            detection_source = 0;
            finish_detection();
            return Source.REMOVE;
        });
    }

    private void finish_detection() {
        if (detection_source > 0) Source.remove(detection_source);
        detection_source = 0;
        probing = false;
        parser.expect_cursor_position = false;
        detected = true;
    }

    // what puts the terminal back the way `enter()` found it
    private string restore_sequence() {
        return (
            (enabled_graphemes ? "\x1b[?2027l" : "") +
            DISABLE_INPUT +
            "\x1b[0m\x1b[?25h" +
            (fullscreen ? "\x1b[?1049l" : "")
        );
    }

    /**
     * Restores the terminal to the state it was in before [method@Terminal.enter].
     */
    internal void leave() {
        if (!active) return;

        leaving();
        if (fullscreen) {
            graphics.clear();
        } else {
            graphics.forget();
        }
        if (flush_source > 0) Source.remove(flush_source);
        if (detection_source > 0) Source.remove(detection_source);
        flush_source = detection_source = 0;
        probing = false;
        parser.expect_cursor_position = false;
        parser.reset();

        write(restore_sequence());
        device.close();
        active = false;
    }

    /**
     * Renders `widget` once as text with escape sequences for its styles and links, for
     * debugging or output that is not interactive. The widget gets its natural size, at
     * most as wide as the terminal. Lines are separated by a newline, without one at the
     * end.
     *
     * The terminal does not need to be active. The widget can be part of another tree,
     * which is laid out again on its next frame.
     */
    public string print(Widget widget) {
        // widgets measure for this terminal instead of the one of their root
        widget.set_printing(this);
        int minimum, natural;
        widget.measure(HORIZONTAL, -1, out minimum, out natural);
        var lines = render_lines(widget, int.min(natural, columns), this);
        widget.set_printing(null);

        widget.queue_resize();
        return string.joinv("\n", lines);
    }

    // `widget` drawn at `width` and its natural height, a line per row, each ending in the
    // default style and without trailing spaces
    internal static string[] render_lines(Widget widget, int width, Terminal terminal) {
        if (!widget.visible || width <= 0) return {};

        int minimum, natural;
        widget.measure(VERTICAL, width, out minimum, out natural);
        if (natural <= 0) return {};

        widget.allocate(0, 0, width, natural);
        var buffer = new Buffer(width, natural);
        buffer.graphemes = terminal.grapheme_clusters;
        buffer.terminal = terminal;
        widget.draw_box(new Canvas(buffer).sub(widget.x, widget.y, widget.width, widget.height));

        string[] lines = {};
        Cell blank = { " ", 1, null, null };
        for (int y = 0; y < natural; y++) {
            // the line ends after its last cell that is not a plain space
            var end = 0;
            for (int x = 0; x < width; x++) {
                unowned Cell cell = buffer.cells[y * width + x];
                if (cell.grapheme != null && !cell.equal(blank)) end = x + cell.width;
            }

            var line = new Buffer(end, 1);
            line.graphemes = buffer.graphemes;
            line.terminal = terminal;
            var styled = false;
            for (int x = 0; x < end; x++) {
                line.cells[x] = buffer.cells[y * width + x];
                styled = styled || line.cells[x].style != null;
            }

            var sb = new StringBuilder();
            // positioned only after a cluster of several characters, whose width terminals disagree on
            line.diff(
                null,
                sb,
                (sb, x, y) => {
                    if (x > 0) sb.append_printf("\x1b[%dG", x + 1);
                },
                true
            );
            if (styled) sb.append("\x1b[0m");
            lines += sb.str;
        }
        return lines;
    }

    /**
     * The width of `text` on this terminal in cells.
     */
    public int display_width(string text) {
        return text_width(text, grapheme_clusters);
    }

    /**
     * Copies `text` to the clipboard with OSC 52, which also works over SSH. Does
     * nothing while no root is presented.
     *
     * Some terminals do not support or allow it, and Glyph cannot detect that. tmux
     * needs its `set-clipboard` option set to `on`.
     */
    public void copy(string text) {
        if (active) write("\x1b]52;c;" + Base64.encode(text.data) + "\x1b\\");
    }

    internal void write(string data) {
        device.write(data);
    }

    // `width` and `height` are the size in pixels, 0 when not known
    internal void set_size(int columns, int rows, int width = 0, int height = 0) {
        var cell_width = width > 0 ? (double)width / columns : DEFAULT_CELL_WIDTH;
        var cell_height = height > 0 ? (double)height / rows : DEFAULT_CELL_HEIGHT;
        if (
            columns == this.columns &&
            rows == this.rows &&
            cell_width == this.cell_width &&
            cell_height == this.cell_height
        )
            return;

        this.cell_width = cell_width;
        this.cell_height = cell_height;
        this.columns = columns;
        this.rows = rows;
        resized();
    }

    /**
     * Parses `data` as input. Unless it is `complete`, a trailing incomplete escape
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
                if (key.action == RELEASE) {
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
            case KITTY_KEYBOARD:
                kitty_keyboard = true;
                break;
            case MODE:
                // 1 set, 2 reset, 3 permanently set; 0 unknown and 4 permanently reset
                var supported = reply.value >= 1 && reply.value <= 3;
                if (reply.mode == 2026) synchronized_output = supported;
                if (reply.mode == 2027) {
                    // 2 is supported but off
                    if (reply.value == 2 && active) {
                        write("\x1b[?2027h");
                        enabled_graphemes = true;
                        device.set_restore(restore_sequence());
                    }
                    grapheme_clusters = grapheme_clusters || supported;
                }
                break;
            case CURSOR_POSITION:
                parser.expect_cursor_position = false;
                // the probe starts in column 1, so a cluster advanced to column 3
                if (probing && reply.value == 3)
                    grapheme_clusters = true;
                break;
            case COLOR:
                var color = parse_color(reply.text);
                if (color == null) break;
                if (reply.mode == 4) {
                    if (reply.value < 0 || reply.value >= 16) break;
                    palette[reply.value] = color;
                    palette_changed();
                } else if (reply.mode == 10) {
                    foreground_color = color;
                } else {
                    background_color = color;
                    var luminance = 0.2126 * color.red + 0.7152 * color.green + 0.0722 * color.blue;
                    dark_background = luminance < 128;
                }
                break;
            case InputParser.ReplyKind.VERSION:
                program = reply.text;
                // versions that show placeholders but do not answer the query for them yet
                if (program.has_prefix("kitty(") || program.has_prefix("ghostty"))
                    kitty_graphics = true;
                break;
            case GRAPHICS:
                // the keys the terminal supports are repeated: `i=31,e=T,U=1;OK`
                var parts = reply.text.split(";", 2);
                if (parts.length == 2 && parts[1] == "OK" && "U=1" in parts[0].split(","))
                    kitty_graphics = true;
                break;
            case DEVICE_ATTRIBUTES:
                if (detected) break;
                if (!probing && !grapheme_clusters && active) {
                    probing = true;
                    parser.expect_cursor_position = true;
                    write(GRAPHEME_PROBE);
                    // the time the first reply took is not the probe's
                    await_detection();
                    break;
                }
                finish_detection();
                break;
        }
    }

    /**
     * One of the 16 theme colors, null until the terminal reports it.
     */
    public RgbColor? get_palette_color(int index) {
        if (index < 0 || index >= palette.length) return null;
        return palette[index];
    }

    internal static ColorProfile detect_color_profile(
        string? no_color,
        string? colorterm,
        string? term,
        string? term_program
    ) {
        // https://no-color.org: any value other than empty disables colors
        if (no_color != null && no_color != "")
            return NO_COLOR;
        if (term == "dumb") return NO_COLOR;

        if (colorterm == "truecolor" || colorterm == "24bit") return TRUE_COLOR;

        switch (term_program) {
            case "iTerm.app":
            case "WezTerm":
            case "ghostty":
            case "vscode":
                return TRUE_COLOR;
            case "Apple_Terminal":
                return ANSI256;
        }

        if (term != null) {
            string[] truecolor = {
                "xterm-kitty",
                "xterm-ghostty",
                "wezterm",
                "alacritty",
                "foot",
                "contour",
            };
            foreach (var name in truecolor) {
                if (term.has_prefix(name)) return TRUE_COLOR;
            }
            if (term.contains("256color")) return ANSI256;
        }
        return ANSI;
    }

    // `rgb:R/G/B` with 1 to 4 hex digits per channel, as used by OSC 10 and 11
    internal static RgbColor? parse_color(string spec) {
        if (!spec.has_prefix("rgb:")) return null;
        var channels = spec.substring(4).split("/");
        if (channels.length != 3) return null;

        uint8 values[3];
        for (int i = 0; i < 3; i++) {
            var digits = channels[i];
            if (digits.length < 1 || digits.length > 4) return null;
            uint64 value;
            if (!uint64.try_parse("0x" + digits, out value)) return null;
            var max = (1 << (4 * digits.length)) - 1;
            values[i] = (uint8)Math.round(value * 255.0 / max);
        }
        return new RgbColor(values[0], values[1], values[2]);
    }

    public override void dispose() {
        leave();
        resume();
        base.dispose();
    }
}

/**
 * The input and output of a [class@Terminal]. Separate from the class hierarchy to
 * keep these hooks out of the public API.
 */
internal abstract class Glyph.Device {
    protected unowned Terminal terminal;

    protected Device(Terminal terminal) {
        this.terminal = terminal;
    }

    public abstract void open() throws TerminalError;
    public abstract void close();

    /**
     * Leaves the signals sent from the keyboard to the program using the terminal.
     */
    public virtual void suspend() {}
    public virtual void resume() {}

    public abstract void write(string data);

    /**
     * Called while open with the sequence that restores the terminal, for devices that
     * have to write it when the process ends without leaving.
     */
    public virtual void set_restore(string sequence) {}
}
