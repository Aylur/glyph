[CCode (cname="TIOCGWINSZ", cheader_filename="sys/ioctl.h")]
private extern const ulong TIOCGWINSZ;

/**
 * The process's controlling terminal through stdin and stdout.
 */
internal class Glyph.TtyDevice : Device {
    private const int IN = Posix.STDIN_FILENO;
    private const int OUT = Posix.STDOUT_FILENO;

    private Posix.termios original;
    private uint input_source = 0;
    private uint resize_source = 0;
    private uint[] signal_sources = {};

    public TtyDevice(Terminal terminal) {
        base(terminal);
    }

    public override void open() throws TerminalError {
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

        update_size();

        input_source = new IOChannel.unix_new(IN).add_watch(IOCondition.IN, on_input);
        resize_source = Unix.signal_add(Posix.Signal.WINCH, () => {
            update_size();
            return Source.CONTINUE;
        });

        signal_sources = {
            watch_signal(Posix.Signal.INT, "interrupted"),
            watch_signal(Posix.Signal.TERM, "terminated"),
            watch_signal(Posix.Signal.HUP, "hung-up"),
        };
    }

    public override void close() {
        Source.remove(input_source);
        Source.remove(resize_source);
        input_source = resize_source = 0;
        foreach (var id in signal_sources) Source.remove(id);
        signal_sources = {};

        Posix.tcsetattr(IN, Posix.TCSAFLUSH, original);
    }

    public override void write(string data) {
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

    private uint watch_signal(int signum, string name) {
        return Unix.signal_add(signum, () => {
            var id = Signal.lookup(name, typeof(Terminal));
            if (Signal.has_handler_pending(terminal, id, 0, true)) {
                Signal.emit(terminal, id, 0);
                return Source.CONTINUE;
            }

            terminal.leave();
            Posix.signal(signum, Posix.SIG_DFL);
            Posix.raise(signum);
            return Source.REMOVE;
        });
    }

    private void update_size() {
        // struct winsize is four ushorts: rows, columns, xpixel, ypixel
        ushort ws[4] = {};
        if (Posix.ioctl(OUT, (int)TIOCGWINSZ, ws) == 0 && ws[1] > 0) {
            terminal.set_size(ws[1], ws[0]);
        }
    }

    private bool on_input(IOChannel channel, IOCondition condition) {
        var buf = new uint8[4096];
        var n = Posix.read(channel.unix_get_fd(), buf, buf.length);
        if (n <= 0) return Source.REMOVE;

        terminal.receive(buf[0:n], false);
        return Source.CONTINUE;
    }
}
