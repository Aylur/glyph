public abstract class Glyph.Root : Widget, Container {
    private Buffer? front;
    private uint frame_source = 0;
    private bool needs_layout = true;
    private Widget? _child;
    private Surface? surface;

    public Terminal terminal { get; construct; }

    public Widget? child {
        get { return _child; }
        set {
            if (_child == value) return;

            if (value != null && value.parent != null) value.parent.remove_child(value);
            if (_child != null) _child.parent = null;
            _child = value;
            if (value != null) value.parent = this;
        }
    }

    public void insert_child(Widget? after, Widget child) {
        this.child = child;
    }

    public void remove_child(Widget child) {
        if (_child == child) this.child = null;
    }

    public Widget? get_first_child() {
        return _child;
    }

    public Widget? get_last_child() {
        return _child;
    }

    construct {
        terminal.resized.connect(on_resized);
    }

    private void on_resized() {
        front = null;
        schedule_frame(true);
    }

    /**
     * Takes over the terminal and draws the first frame.
     */
    public void present() throws TerminalError {
        if (surface == null) {
            critical("%s does not set a surface", get_type().name());
            return;
        }

        surface.enter();
        front = null;
        schedule_frame(true);
    }

    /**
     * Stops drawing and restores the terminal.
     */
    public void close() {
        if (frame_source > 0) {
            Source.remove(frame_source);
            frame_source = 0;
        }
        surface?.leave();
        front = null;
    }

    // called by subclasses from their `construct` block
    internal void set_surface(Surface surface) {
        this.surface = surface;
    }

    internal void schedule_frame(bool layout) {
        needs_layout = needs_layout || layout;
        if (frame_source > 0 || !terminal.active) return;

        frame_source = Idle.add(
            () => {
                frame_source = 0;
                render();
                return Source.REMOVE;
            },
            Priority.DEFAULT_IDLE
        );
    }

    private void render() {
        int frame_width = 0, frame_height = 0;
        surface.frame_size(out frame_width, out frame_height);

        if (needs_layout) {
            allocate(0, 0, frame_width, frame_height);
            needs_layout = false;
        }

        var back = new Buffer(frame_width, frame_height);
        draw(new Canvas(back).sub(x, y, width, height));

        if (front != null && (front.width != frame_width || front.height != frame_height)) {
            front = null;
        }

        var sb = new StringBuilder("\x1b[?2026h");
        if (front == null) surface.clear_frame(sb);
        back.diff(front, sb, surface.move_cursor);
        sb.append("\x1b[0m\x1b[?2026l");

        terminal.write(sb.str);
        front = back;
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
        close();
        child = null;
        base.dispose();
    }
}
