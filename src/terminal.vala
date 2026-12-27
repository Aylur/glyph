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

    public int columns { get; private set; default = 80; }
    public int rows { get; private set; default = 24; }
    public bool active { get; private set; }

    public signal void resized();

    // TODO: replace with a proper key event once the input parser exists
    public signal void key_pressed(uint codepoint);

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
        write("\x1b[?1049h\x1b[?25l\x1b[2J");
        update_size();

        input_source = new IOChannel.unix_new(IN).add_watch(IOCondition.IN, on_input);
        resize_source = Unix.signal_add(Posix.Signal.WINCH, () => {
            update_size();
            resized();
            return Source.CONTINUE;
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

        write("\x1b[0m\x1b[?25h\x1b[?1049l");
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

        var text = ((string)buf).substring(0, (long)n);
        if (!text.validate()) return Source.CONTINUE;

        unichar c;
        for (int i = 0; text.get_next_char(ref i, out c);) {
            key_pressed((uint)c);
        }
        return Source.CONTINUE;
    }

    public override void dispose() {
        leave();
        base.dispose();
    }
}
