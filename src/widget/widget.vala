public abstract class Glyph.Widget : Object {
    private unowned Container? _parent;

    private Edges _margin = new Edges.uniform(0);
    private Edges _padding = new Edges.uniform(0);

    [CCode (notify=false)]
    public Edges margin {
        get { return _margin; }
        set {
            var edges = value ?? new Edges.uniform(0);
            if (_margin.equal(edges)) return;
            _margin = edges;
            notify_property("margin");
        }
    }

    [CCode (notify=false)]
    public Edges padding {
        get { return _padding; }
        set {
            var edges = value ?? new Edges.uniform(0);
            if (_padding.equal(edges)) return;
            _padding = edges;
            notify_property("padding");
        }
    }
    public Border? border { get; set; }

    /**
     * Minimum width of the border box, -1 if unset.
     */
    public int width_request { get; set; default = -1; }

    /**
     * Minimum height of the border box, -1 if unset.
     */
    public int height_request { get; set; default = -1; }

    public bool hexpand { get; set; }
    public bool vexpand { get; set; }
    public bool visible { get; set; default = true; }

    /**
     * Border box relative to the parent's content box.
     */
    public int x { get; private set; }
    public int y { get; private set; }
    public int width { get; private set; }
    public int height { get; private set; }

    /**
     * Meant to be set by [iface@Container] implementations, which store the
     * child themselves. Setting it does not add or remove the widget from a
     * container's children.
     */
    [CCode (notify=false)]
    public Container? parent {
        get { return _parent; }
        set {
            if (_parent == value) return;

            _parent?.queue_resize();
            _parent = value;
            _parent?.queue_resize();
            notify_property("parent");
        }
    }

    construct {
        notify.connect((pspec) => {
            switch (pspec.name) {
                case "margin":
                case "padding":
                case "border":
                case "width-request":
                case "height-request":
                case "hexpand":
                case "vexpand":
                case "visible":
                    queue_resize();
                    break;
            }
        });
    }

    private int box_extra(Orientation orientation) {
        var borders = border == null ? 0 : 2;
        return _margin.along(orientation) + borders + _padding.along(orientation);
    }

    /**
     * Measures the margin box of this widget.
     *
     * @param orientation the axis to measure
     * @param for_size the available size of the margin box on the opposite axis, -1 if unknown
     */
    public void measure(Orientation orientation, int for_size, out int minimum, out int natural) {
        if (!visible) {
            minimum = natural = 0;
            return;
        }

        var extra = box_extra(orientation);
        var opposite_extra = box_extra(orientation.opposite());
        var content_for_size = for_size < 0 ? -1 : int.max(0, for_size - opposite_extra);

        measure_content(orientation, content_for_size, out minimum, out natural);
        minimum = int.max(0, minimum) + extra;
        natural = int.max(minimum, natural + extra);

        var request = orientation == Orientation.HORIZONTAL ? width_request : height_request;
        if (request >= 0) {
            var with_margin = request + margin.along(orientation);
            minimum = int.max(minimum, with_margin);
            natural = int.max(natural, with_margin);
        }
    }

    /**
     * Assigns the margin box of this widget relative to its parent's content box.
     */
    public void allocate(int x, int y, int width, int height) {
        this.x = x + margin.left;
        this.y = y + margin.top;
        this.width = int.max(0, width - margin.horizontal());
        this.height = int.max(0, height - margin.vertical());

        allocate_content(
            int.max(0, width - box_extra(Orientation.HORIZONTAL)),
            int.max(0, height - box_extra(Orientation.VERTICAL))
        );
    }

    /**
     * Measures the content box, excluding margin, border and padding.
     */
    protected virtual void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
    }

    /**
     * Lays out children inside a content box of the given size
     * by calling [method@Widget.allocate] on each of them.
     */
    protected virtual void allocate_content(int width, int height) {}

    /**
     * Draws the content box.
     */
    protected virtual void snapshot(Canvas canvas) {}

    protected void snapshot_child(Widget child, Canvas canvas) {
        if ((Widget?)child._parent != this) {
            critical("snapshot_child called on a widget that is not a child");
            return;
        }
        child.draw(canvas.sub(child.x, child.y, child.width, child.height));
    }

    internal void draw(Canvas border_box) {
        if (!visible) return;

        border_box.draw_border(border);

        var b = border == null ? 0 : 1;
        snapshot(
            border_box.sub(
                b + padding.left,
                b + padding.top,
                width - 2 * b - padding.horizontal(),
                height - 2 * b - padding.vertical()
            )
        );
    }

    /**
     * Schedules a new layout pass and redraw.
     */
    public void queue_resize() {
        get_root()?.schedule_frame(true);
    }

    /**
     * Schedules a redraw without layout.
     */
    public void queue_draw() {
        get_root()?.schedule_frame(false);
    }

    /**
     * The root of the tree this widget is in, null if it is not attached to one.
     */
    public Root? get_root() {
        unowned Widget widget = this;
        while (widget._parent != null) widget = (Widget)widget._parent;
        return widget as Root;
    }
}
