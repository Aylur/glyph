/**
 * An application drawing on a [class@Terminal]. Runs while one of its roots
 * is open, see [property@Root:application], and quits on SIGINT, SIGTERM and
 * SIGHUP, restoring the terminal.
 *
 * Its roots form a stack: presenting one puts it on top and closes the one on
 * screen without removing it, and closing the top one presents the one below
 * again. Actions and command line handling come from [class@Gio.Application].
 */
public class Glyph.Application : GLib.Application {
    private Terminal _terminal;
    // the open roots, the one on screen last
    private GenericArray<Root> roots = new GenericArray<Root>();
    private bool quitting = false;

    /**
     * The terminal roots of the application draw on, the controlling
     * terminal unless set at construction.
     */
    public Terminal terminal {
        get { return _terminal; }
        construct { _terminal = value; }
    }

    public Application(
        string? application_id = null,
        ApplicationFlags flags = ApplicationFlags.DEFAULT_FLAGS
    ) {
        Object(application_id: application_id, flags: flags);
    }

    construct {
        if (_terminal == null) _terminal = new Terminal();

        _terminal.interrupted.connect(quit);
        _terminal.terminated.connect(quit);
        _terminal.hung_up.connect(quit);
    }

    /**
     * The root on screen, or the one presented again once the terminal is
     * free, null when none is open.
     */
    public Root? get_active_root() {
        return roots.length > 0 ? roots[roots.length - 1] : null;
    }

    /**
     * The open roots, the active one last.
     */
    public Root[] get_roots() {
        Root[] open = {};
        foreach (var root in roots) open += root;
        return open;
    }

    // called before `root` enters the terminal, returns the root that made room for it
    internal Root? presenting(Root root) {
        var top = get_active_root();
        if (top == null || top == root || !top.is_presented()) return null;

        top.suspend();
        return top;
    }

    // called once `root` is on screen
    internal void presented(Root root) {
        var was_empty = roots.length == 0;
        roots.remove(root);
        roots.add(root);
        if (was_empty) hold();
    }

    // called once `root` closed
    internal void closed(Root root) {
        uint index;
        if (!roots.find(root, out index)) return;
        var was_top = index == roots.length - 1;
        // removed before its reference is dropped, since disposing the root closes it again
        roots.steal_index(index);

        if (roots.length == 0) {
            release();
            return;
        }
        if (!was_top || quitting) return;

        try {
            get_active_root().present();
        } catch (TerminalError error) {
            warning("presenting %s again: %s", get_active_root().get_type().name(), error.message);
        }
    }

    public override void shutdown() {
        quitting = true;
        while (roots.length > 0) roots[roots.length - 1].close();
        base.shutdown();
    }

    public override void dispose() {
        if (_terminal != null) {
            _terminal.interrupted.disconnect(quit);
            _terminal.terminated.disconnect(quit);
            _terminal.hung_up.disconnect(quit);
        }
        base.dispose();
    }
}
