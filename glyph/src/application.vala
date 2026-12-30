/**
 * An application drawing on a [class@Terminal]. It runs while at least one of its
 * roots is open, see [property@Root:application].
 *
 * Roots form a stack. Presenting a root puts it on top and takes the previous one
 * off screen. Closing the top root presents the one below it again.
 *
 * The application restores the terminal and quits on:
 *
 *  - SIGINT
 *  - SIGTERM
 *  - SIGHUP
 */
public class Glyph.Application : GLib.Application {
    private Terminal _terminal;
    // the open roots, the one on screen last
    private GenericArray<Root> roots = new GenericArray<Root>();
    private bool quitting = false;

    /**
     * The terminal to draw on, by default the controlling terminal.
     */
    public Terminal terminal {
        get { return _terminal; }
        construct { _terminal = value; }
    }

    public Application(string? application_id = null, ApplicationFlags flags = DEFAULT_FLAGS) {
        Object(application_id: application_id, flags: flags);
    }

    construct {
        if (_terminal == null) _terminal = new Terminal();

        _terminal.interrupted.connect(quit);
        _terminal.terminated.connect(quit);
        _terminal.hung_up.connect(quit);
        _terminal.notify["suspended"].connect(on_suspended);
        if (_terminal.suspended) hold();
    }

    /**
     * The root at the top of the stack, null when none is open.
     */
    public Root? get_active_root() {
        return roots.length > 0 ? roots[roots.length - 1] : null;
    }

    /**
     * The open roots from the bottom of the stack to the top.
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

    // whatever has the terminal meanwhile may outlast the open roots
    private void on_suspended() {
        if (_terminal.suspended) {
            hold();
        } else {
            release();
        }
    }

    public override void shutdown() {
        quitting = true;
        while (roots.length > 0) roots[roots.length - 1].close();
        _terminal.resume();
        base.shutdown();
    }

    public override void dispose() {
        if (_terminal != null) {
            _terminal.interrupted.disconnect(quit);
            _terminal.terminated.disconnect(quit);
            _terminal.hung_up.disconnect(quit);
            _terminal.notify["suspended"].disconnect(on_suspended);
        }
        base.dispose();
    }
}
