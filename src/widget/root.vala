internal abstract class Glyph.Surface {
    public Terminal terminal { get; private set; }

    protected Surface(Terminal terminal) {
        this.terminal = terminal;
    }

    /**
     * Whether the frame fills the alternate screen, see [method@Terminal.enter].
     */
    public abstract bool fullscreen { get; }

    public virtual void enter() {}

    /**
     * Appends what is needed to leave the terminal, before it is restored.
     */
    public virtual void leave(StringBuilder sb) {}

    public abstract void frame_size(out int width, out int height);

    /**
     * Appends what is needed before drawing every cell of a frame from scratch.
     */
    public abstract void clear_frame(StringBuilder sb);

    /**
     * Appends the sequence moving the cursor to a cell of the frame.
     */
    public abstract void move_cursor(StringBuilder sb, int x, int y);
}

public abstract class Glyph.Root : Widget, Container {
    private Buffer front = new Buffer(0, 0);
    private Buffer back = new Buffer(0, 0);
    private bool full_redraw = true;
    private bool needs_layout = true;
    private bool needs_paint = true;
    private Widget? _child;
    private Surface? surface;
    private Dispatcher dispatcher;
    private bool presented = false;
    private Widget? _focus_widget;

    private Terminal _terminal;

    /**
     * The terminal to draw on. When not set it is the one of
     * [property@Root:application], or without an application the controlling terminal.
     */
    public Terminal terminal {
        get { return _terminal; }
        construct { _terminal = value; }
    }

    /**
     * The application this root is part of, which runs while it is open.
     */
    public Application? application { get; construct; }

    /**
     * The widget key events are sent to, the root itself when null or when the
     * widget is not part of this root.
     */
    [CCode (notify=false)]
    public Widget? focus_widget {
        get { return _focus_widget; }
        set {
            if (_focus_widget == value) return;

            var old = _focus_widget;
            _focus_widget = value;
            old?.set_has_focus(false);
            value?.set_has_focus(true);
            dispatcher.focus_changed(old, value);
            notify_property("focus-widget");
            // the cursor follows the focus
            queue_draw();
        }
    }

    public Widget? child {
        get { return _child; }
        set {
            if (_child == value) return;

            // the old parent may hold the only reference
            var keep_alive = value;
            if (keep_alive != null && keep_alive.parent != null)
                keep_alive.parent.remove_child(keep_alive);
            if (_child != null) _child.parent = null;
            _child = keep_alive;
            if (keep_alive != null) keep_alive.parent = this;
        }
    }

    public void insert_child(Widget? after, Widget child) {
        this.child = child;
    }

    public virtual void remove_child(Widget child) {
        if (_child == child) this.child = null;
    }

    public Widget? get_first_child() {
        return _child;
    }

    public Widget? get_last_child() {
        return _child;
    }

    public Widget? get_next_child(Widget child) {
        return null;
    }

    public Widget? get_prev_child(Widget child) {
        return null;
    }

    construct {
        if (_terminal == null) _terminal = application?.terminal ?? new Terminal();
        dispatcher = new Dispatcher(this);
        terminal.key_pressed.connect(on_key);
        terminal.key_released.connect(on_key);
        terminal.mouse_event.connect(on_mouse);
        terminal.frame_clock.paint.connect(on_paint);
        terminal.resized.connect(on_resized);
        // widths of graphemes change with the mode, so everything is measured and drawn again
        terminal.notify["grapheme-clusters"].connect(() => on_resized());
        // images are drawn as pixels instead of half blocks
        terminal.notify["kitty-graphics"].connect(() => on_resized());
        // every color is written again for the new profile
        terminal.notify["color-profile"].connect(() => on_resized());
        // the grapheme probe may have drawn over the frame on screen
        terminal.notify["detected"].connect(() => on_resized());
        terminal.palette_changed.connect(on_resized);
        terminal.leaving.connect(on_leaving);
    }

    private void on_key(KeyEvent event) {
        if (presented) dispatcher.key(event);
    }

    private void on_mouse(MouseEvent event) {
        if (presented) dispatcher.mouse(event);
    }

    private void on_resized() {
        full_redraw = true;
        schedule_frame(true);
    }

    /**
     * Takes over the terminal and draws the first frame. Only one root can be
     * presented on a terminal at a time.
     */
    public void present() throws TerminalError {
        if (surface == null) {
            critical("%s does not set a surface", get_type().name());
            return;
        }
        if (presented) return;

        var suspended = application?.presenting(this);
        try {
            if (terminal.active)
                throw new TerminalError.FAILED("another root is presented on the terminal");
            terminal.enter(surface.fullscreen);
        } catch (TerminalError error) {
            // the root that made room goes back on screen
            try {
                suspended?.present();
            } catch (TerminalError again) {
                warning("presenting %s again: %s", suspended.get_type().name(), again.message);
            }
            throw error;
        }
        surface.enter();
        presented = true;
        full_redraw = true;
        schedule_frame(true);
        application?.presented(this);
    }

    /**
     * Stops drawing and restores the terminal.
     */
    public void close() {
        if (presented) terminal.leave();
        application?.closed(this);
    }

    internal bool is_presented() {
        return presented;
    }

    // stops drawing while the root stays open in its application
    internal void suspend() {
        if (presented) terminal.leave();
    }

    // also reached when the terminal is restored on a signal
    private void on_leaving() {
        if (!presented) return;

        // changes made right before closing, such as the last static child, would be lost
        if (needs_paint)
            on_paint();
        var sb = new StringBuilder();
        surface.leave(sb);
        terminal.write(sb.str);
        presented = false;
        dispatcher.reset();
        full_redraw = true;
    }

    // draws every cell again on the next frame
    internal void redraw() {
        full_redraw = true;
        schedule_frame(false);
    }

    // called by subclasses from their `construct` block
    internal void set_surface(Surface surface) {
        this.surface = surface;
    }

    internal void schedule_frame(bool layout) {
        needs_layout = needs_layout || layout;
        needs_paint = true;
        if (terminal.active) terminal.frame_clock.request_frame();
    }

    private void on_paint() {
        if (!presented || !needs_paint) return;
        needs_paint = false;
        render();
    }

    private void render() {
        int frame_width = 0, frame_height = 0;
        surface.frame_size(out frame_width, out frame_height);

        if (needs_layout || frame_width != back.width || frame_height != back.height) {
            // cleared first, a handler may ask for another layout while this one runs
            needs_layout = false;
            allocate(0, 0, frame_width, frame_height);
        }

        if (back.width != frame_width || back.height != frame_height) {
            back.resize(frame_width, frame_height);
            front.resize(frame_width, frame_height);
            full_redraw = true;
        } else {
            back.clear();
        }
        back.graphemes = terminal.grapheme_clusters;
        back.terminal = terminal;
        draw(new Canvas(back).sub(x, y, width, height));

        var sb = new StringBuilder("\x1b[?2026h");
        if (full_redraw) surface.clear_frame(sb);
        back.diff(full_redraw ? null : front, sb, surface.move_cursor);
        sb.append("\x1b[0m");

        int cursor_x = 0, cursor_y = 0;
        var focus = focus_widget;
        if (
            focus != null &&
            focus.get_root() == this &&
            focus.cursor_position(out cursor_x, out cursor_y)
        ) {
            surface.move_cursor(sb, x + cursor_x, y + cursor_y);
            sb.append("\x1b[?25h");
        } else {
            sb.append("\x1b[?25l");
        }
        sb.append("\x1b[?2026l");

        terminal.write(sb.str);

        var drawn = back;
        back = front;
        front = drawn;
        full_redraw = false;
    }

    protected override void allocate_content(int width, int height) {
        _child?.allocate(0, 0, width, height);
    }

    protected override void snapshot(Canvas canvas) {
        if (_child != null) snapshot_child(_child, canvas);
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        if (_child != null) {
            _child.measure(orientation, for_size, out minimum, out natural);
        } else {
            minimum = natural = 0;
        }
    }

    public override void dispose() {
        terminal.key_pressed.disconnect(on_key);
        terminal.key_released.disconnect(on_key);
        terminal.mouse_event.disconnect(on_mouse);
        terminal.frame_clock.paint.disconnect(on_paint);
        close();
        terminal.leaving.disconnect(on_leaving);
        child = null;
        base.dispose();
    }
}
