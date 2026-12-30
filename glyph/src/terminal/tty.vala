[CCode (cname="TIOCGWINSZ", cheader_filename="sys/ioctl.h")]
private extern const ulong TIOCGWINSZ;

/**
 * The process's controlling terminal through stdin and stdout.
 */
internal class Glyph.TtyDevice : Device {
    private const int IN = Posix.STDIN_FILENO;
    private const int OUT = Posix.STDOUT_FILENO;

    // the device that put the terminal in raw mode, of which there can only be one
    private static unowned TtyDevice? current;
    private static bool exit_hooked = false;
    private static Posix.sighandler_t? previous_abort;

    private Posix.termios original;
    private string restore = "";
    private uint input_source = 0;
    private uint resize_source = 0;
    private uint[] signal_sources = {};
    private Posix.sighandler_t? previous_quit;

    public TtyDevice(Terminal terminal) {
        base(terminal);
    }

    public override void open() throws TerminalError {
        if (current != null) {
            throw new TerminalError.FAILED("the terminal is in use by another Terminal");
        }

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

        restore = "";
        current = this;
        if (!exit_hooked) {
            exit_hooked = true;
            Posix.atexit(restore_now);
        }
        previous_abort = Posix.signal(Posix.Signal.ABRT, on_abort);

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
        if (input_source > 0) Source.remove(input_source);
        Source.remove(resize_source);
        input_source = resize_source = 0;
        foreach (var id in signal_sources) Source.remove(id);
        signal_sources = {};

        Posix.tcsetattr(IN, Posix.TCSAFLUSH, original);

        if (current == this) {
            current = null;
            Posix.signal(Posix.Signal.ABRT, previous_abort ?? Posix.SIG_DFL);
            previous_abort = null;
        }
    }

    public override void suspend() {
        // Handled instead of ignored, since programs started from here would inherit the latter.
        // Ctrl+\ sends SIGQUIT, which GLib has no source for.
        previous_quit = Posix.signal(Posix.Signal.QUIT, on_ignored);
        signal_sources = {
            Unix.signal_add(Posix.Signal.INT, () => Source.CONTINUE),
            watch_signal(Posix.Signal.TERM, "terminated"),
            watch_signal(Posix.Signal.HUP, "hung-up"),
        };
    }

    public override void resume() {
        foreach (var id in signal_sources) Source.remove(id);
        signal_sources = {};
        Posix.signal(Posix.Signal.QUIT, previous_quit ?? Posix.SIG_DFL);
        previous_quit = null;
    }

    private static void on_ignored(int signum) {}

    public override void set_restore(string sequence) {
        restore = sequence;
    }

    // For a process that ends while the terminal is entered, on `exit()` or `abort()`, which
    // would leave the shell in raw mode on the alternate screen. Runs in a signal handler,
    // so it is limited to what is safe there instead of going through `Terminal.leave()`.
    private static void restore_now() {
        if (current == null) return;

        unowned var device = current;
        current = null;
        Posix.write(OUT, device.restore, device.restore.length);
        Posix.tcsetattr(IN, Posix.TCSANOW, device.original);
    }

    private static void on_abort(int signum) {
        var previous = previous_abort;
        restore_now();
        Posix.signal(signum, previous ?? Posix.SIG_DFL);
        Posix.raise(signum);
    }

    public override void write(string data) {
        var length = data.length;
        size_t written = 0;
        while (written < length) {
            var n = Posix.write(OUT, (uint8*)data + written, length - written);
            if (n < 0) {
                if (Posix.errno == Posix.EINTR) continue;
                if (Posix.errno != Posix.EAGAIN) return;

                // stdout does not block, so wait for the terminal to take more
                Posix.pollfd[] fds = { Posix.pollfd() { fd = OUT, events = Posix.POLLOUT } };
                Posix.poll(fds, -1);
                continue;
            }
            written += n;
        }
    }

    private uint watch_signal(int signum, string name) {
        return Unix.signal_add(signum, () => {
            return deliver(signum, name) ? Source.CONTINUE : Source.REMOVE;
        });
    }

    // Emits the signal of the terminal called `name`, or without a handler for it restores
    // the terminal and ends the process through the default action of `signum`. Returns
    // whether there was a handler.
    private bool deliver(int signum, string name) {
        var id = Signal.lookup(name, typeof(Terminal));
        if (Signal.has_handler_pending(terminal, id, 0, true)) {
            Signal.emit(terminal, id, 0);
            return true;
        }

        terminal.leave();
        Posix.signal(signum, Posix.SIG_DFL);
        Posix.raise(signum);
        return false;
    }

    public void update_size() {
        // struct winsize is four ushorts: rows, columns, xpixel, ypixel
        ushort ws[4] = {};
        if (Posix.ioctl(OUT, (int)TIOCGWINSZ, ws) == 0 && ws[1] > 0) {
            terminal.set_size(ws[1], ws[0], ws[2], ws[3]);
        }
    }

    private bool on_input(IOChannel channel, IOCondition condition) {
        var buf = new uint8[4096];
        var n = Posix.read(channel.unix_get_fd(), buf, buf.length);
        if (n < 0 && (Posix.errno == Posix.EINTR || Posix.errno == Posix.EAGAIN))
            return Source.CONTINUE;

        if (n <= 0) {
            // the terminal is gone, which is a hang up even when SIGHUP does not follow
            input_source = 0;
            deliver(Posix.Signal.HUP, "hung-up");
            return Source.REMOVE;
        }

        terminal.receive(buf[0:n], false);
        return Source.CONTINUE;
    }
}
