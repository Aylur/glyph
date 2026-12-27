public enum Glyph.Align {
    /**
     * Take all the space given.
     */
    FILL,
    START,
    CENTER,
    END;

    internal int offset(int extra) {
        switch (this) {
            case CENTER:
                return extra / 2;
            case END:
                return extra;
            default:
                return 0;
        }
    }
}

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

    /**
     * How the widget is placed horizontally when it is given more width than it needs.
     */
    public Align halign { get; set; default = Align.FILL; }

    /**
     * How the widget is placed vertically when it is given more height than it needs.
     */
    public Align valign { get; set; default = Align.FILL; }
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
                case "halign":
                case "valign":
                case "visible":
                    queue_resize();
                    break;
            }
        });
    }

    private int box_extra(Orientation orientation) {
        return _margin.along(orientation) + border_and_padding(orientation);
    }

    private int border_and_padding(Orientation orientation) {
        var borders = border == null ? 0 : 2;
        return borders + _padding.along(orientation);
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
     * Unless [property@Widget:halign] and [property@Widget:valign] are
     * [enum@Glyph.Align.FILL], the widget takes its natural size within it.
     */
    public void allocate(int x, int y, int width, int height) {
        var available_width = int.max(0, width - margin.horizontal());
        var available_height = int.max(0, height - margin.vertical());

        var border_width = available_width;
        if (halign != Align.FILL) {
            int minimum, natural;
            measure(Orientation.HORIZONTAL, -1, out minimum, out natural);
            border_width = int.min(available_width, natural - margin.horizontal());
        }

        var border_height = available_height;
        if (valign != Align.FILL) {
            int minimum, natural;
            measure(
                Orientation.VERTICAL,
                border_width + margin.horizontal(),
                out minimum,
                out natural
            );
            border_height = int.min(available_height, natural - margin.vertical());
        }

        this.x = x + margin.left + halign.offset(available_width - border_width);
        this.y = y + margin.top + valign.offset(available_height - border_height);
        this.width = border_width;
        this.height = border_height;

        allocate_content(
            int.max(0, border_width - border_and_padding(Orientation.HORIZONTAL)),
            int.max(0, border_height - border_and_padding(Orientation.VERTICAL))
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
