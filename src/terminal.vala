[CCode (cname="TIOCGWINSZ", cheader_filename="sys/ioctl.h")]
private extern const ulong TIOCGWINSZ;

public errordomain Glyph.TerminalError {
    NOT_A_TTY,
    FAILED,
}

/**
 * Owns the controlling terminal: raw mode, alternate screen, size and input.
 */
public class Glyph.Terminal : Object {
    private const int IN = Posix.STDIN_FILENO;
    private const int OUT = Posix.STDOUT_FILENO;

    private Posix.termios original;
    private uint input_source = 0;
    private uint resize_source = 0;
    private uint[] signal_sources = {};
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

    /**
     * Switches to raw mode and the alternate screen and starts listening for input.
     */
    public void enter() throws TerminalError {
        if (active) return;

        if (!Posix.isatty(IN) || !Posix.isatty(OUT)) {
            throw new TerminalError.NOT_A_TTY("stdin and stdout must be a terminal");
        }

        if (Posix.tcgetattr(IN, out original) != 0) {
            throw new TerminalError.FAILED("tcgetattr: %s", Posix.strerror(Posix.errno));
        }

        var raw = original;
        Posix.cfmakeraw(ref raw);
        if (Posix.tcsetattr(IN, Posix.TCSAFLUSH, raw) != 0) {
            throw new TerminalError.FAILED("tcsetattr: %s", Posix.strerror(Posix.errno));
        }

        active = true;
        write("\x1b[?1049h\x1b[?25l\x1b[2J" + ENABLE_INPUT);
        update_size();

        input_source = new IOChannel.unix_new(IN).add_watch(IOCondition.IN, on_input);
        resize_source = Unix.signal_add(Posix.Signal.WINCH, () => {
            update_size();
            resized();
            return Source.CONTINUE;
        });

        signal_sources = {
            watch_signal(Posix.Signal.INT, "interrupted"),
            watch_signal(Posix.Signal.TERM, "terminated"),
            watch_signal(Posix.Signal.HUP, "hung-up"),
        };
    }

    private uint watch_signal(int signum, string name) {
        return Unix.signal_add(signum, () => {
            var id = Signal.lookup(name, typeof(Terminal));
            if (Signal.has_handler_pending(this, id, 0, true)) {
                Signal.emit(this, id, 0);
                return Source.CONTINUE;
            }

            leave();
            Posix.signal(signum, Posix.SIG_DFL);
            Posix.raise(signum);
            return Source.REMOVE;
        });
    }

    /**
     * Restores the terminal to the state it was in before [method@Terminal.enter].
     */
    public void leave() {
        if (!active) return;

        Source.remove(input_source);
        Source.remove(resize_source);
        input_source = resize_source = 0;
        foreach (var id in signal_sources) Source.remove(id);
        signal_sources = {};
        if (flush_source > 0) Source.remove(flush_source);
        flush_source = 0;
        parser.reset();

        write(DISABLE_INPUT + "\x1b[0m\x1b[?25h\x1b[?1049l");
        Posix.tcsetattr(IN, Posix.TCSAFLUSH, original);
        active = false;
    }

    public void write(string data) {
        size_t written = 0;
        while (written < data.length) {
            var n = Posix.write(OUT, (uint8*)data + written, data.length - written);
            if (n < 0) {
                if (Posix.errno == Posix.EINTR || Posix.errno == Posix.EAGAIN) continue;
                return;
            }
            written += n;
        }
    }

    private void update_size() {
        // struct winsize is four ushorts: rows, columns, xpixel, ypixel
        ushort ws[4] = {};
        if (Posix.ioctl(OUT, (int)TIOCGWINSZ, ws) == 0 && ws[1] > 0) {
            columns = ws[1];
            rows = ws[0];
        }
    }

    private bool on_input(IOChannel channel, IOCondition condition) {
        var buf = new uint8[4096];
        var n = Posix.read(channel.unix_get_fd(), buf, buf.length);
        if (n <= 0) return Source.REMOVE;

        if (flush_source > 0) {
            Source.remove(flush_source);
            flush_source = 0;
        }

        dispatch(parser.feed(buf[0:n]));

        if (parser.needs_flush) {
            flush_source = Timeout.add(ESCAPE_TIMEOUT_MS, () => {
                flush_source = 0;
                dispatch(parser.flush());
                return Source.REMOVE;
            });
        }
        return Source.CONTINUE;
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
