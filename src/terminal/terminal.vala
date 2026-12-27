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

    // kitty keyboard protocol with "disambiguate escape codes", SGR mouse with any-event
    // tracking, bracketed paste and focus reporting; terminals ignore what they do not support
    private const string ENABLE_INPUT = "\x1b[>1u\x1b[?1000h\x1b[?1003h\x1b[?1006h\x1b[?2004h\x1b[?1004h";
    private const string DISABLE_INPUT = "\x1b[?1004l\x1b[?2004l\x1b[?1006l\x1b[?1003l\x1b[?1000l\x1b[<u";

    public int columns { get; private set; default = 80; }
    public int rows { get; private set; default = 24; }
    public bool active { get; private set; }

    /**
     * Whether the terminal window has focus, for terminals that report it.
     */
    public bool focused { get; private set; default = true; }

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
    }

    /**
     * Restores the terminal to the state it was in before [method@Terminal.enter].
     */
    public void leave() {
        if (!active) return;

        if (flush_source > 0) Source.remove(flush_source);
        flush_source = 0;
        parser.reset();

        write(DISABLE_INPUT + "\x1b[0m\x1b[?25h\x1b[?1049l");
        device.close();
        active = false;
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
            }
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
