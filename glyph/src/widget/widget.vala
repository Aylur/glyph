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

public class Glyph.Widget : Object, EventTarget {
    private unowned Widget? _parent;
    // set on the top of the tree while `Terminal.print()` draws a widget in it
    private unowned Terminal? printing;

    private GenericArray<EventController> controllers = new GenericArray<EventController>();
    private bool _has_focus = false;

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

    private LayoutManager? _layout_manager;
    // the settings of this widget in the layout of its parent
    internal LayoutChild? layout_child;

    /**
     * Measures and places the children, instead of the widget doing so itself. A
     * layout manager can only be set on one widget.
     *
     * Setting it on a widget that comes with one replaces its layout, so
     * properties such as [property@Box:spacing] have no effect anymore.
     */
    [CCode (notify=false)]
    public LayoutManager? layout_manager {
        get { return _layout_manager; }
        set {
            if (_layout_manager == value) return;
            if (value != null && value.widget != null) {
                critical("layout_manager: already set on %s", value.widget.get_type().name());
                return;
            }

            _layout_manager?.set_owner(null);
            _layout_manager = value;
            _layout_manager?.set_owner(this);
            queue_resize();
            notify_property("layout-manager");
        }
    }

    /**
     * Minimum width of the border box, -1 if unset.
     */
    public int width_request { get; set; default = -1; }

    /**
     * Minimum height of the border box, -1 if unset.
     */
    public int height_request { get; set; default = -1; }

    /**
     * Whether the widget can take keyboard focus, see [method@Widget.grab_focus].
     */
    public bool focusable { get; set; }

    /**
     * Whether the widget is the focus widget of its [class@Root].
     */
    public bool has_focus {
        get { return _has_focus; }
    }

    public bool hexpand { get; set; }
    public bool vexpand { get; set; }

    /**
     * How the widget is placed horizontally when it is given more width than it needs.
     */
    public Align halign { get; set; default = FILL; }

    /**
     * How the widget is placed vertically when it is given more height than it needs.
     */
    public Align valign { get; set; default = FILL; }
    public bool visible { get; set; default = true; }

    /**
     * Border box relative to the parent's content box.
     */
    public int x { get; private set; }
    public int y { get; private set; }
    public int width { get; private set; }
    public int height { get; private set; }

    /**
     * Meant to be set by the implementation of the parent, which stores the
     * child itself. Setting it does not add or remove the widget from a
     * container's children. Children of a widget that is not a [class@Container]
     * are private to it: they are neither picked nor reached by moving the focus.
     */
    [CCode (notify=false)]
    public Widget? parent {
        get { return _parent; }
        set {
            if (_parent == value) return;

            release_focus(get_root());
            _parent?.queue_resize();
            _parent = value;
            _parent?.queue_resize();
            notify_property("parent");
        }
    }

    /**
     * Makes this widget the focus widget of its [class@Root]. Fails when the
     * widget is not focusable, not shown or not part of a root.
     */
    public bool grab_focus() {
        var root = get_root();
        if (root == null || !focusable || !is_drawn()) return false;

        root.focus_widget = this;
        return true;
    }

    internal void set_has_focus(bool focus) {
        if (_has_focus == focus) return;
        _has_focus = focus;
        notify_property("has-focus");
    }

    // focus inside a widget that is removed or hidden goes back to the root
    private void release_focus(Root? root) {
        var focus = root?.focus_widget;
        if (focus != null && (focus == this || is_ancestor_of(focus))) root.focus_widget = null;
    }

    internal bool is_ancestor_of(Widget widget) {
        for (var parent = widget.parent; parent != null; parent = parent.parent) {
            if (parent == this) return true;
        }
        return false;
    }

    // visible along with all of its ancestors
    internal bool is_drawn() {
        for (Widget? widget = this; widget != null; widget = widget.parent) {
            if (!widget.visible) return false;
        }
        return true;
    }

    // the cursor of an Editable, false when there is none
    internal bool cursor_in_border_box(out int x, out int y) {
        x = y = 0;
        int cursor_x = 0, cursor_y = 0;
        var editable = this as Editable;
        if (editable == null || !editable.get_cursor_position(out cursor_x, out cursor_y))
            return false;

        int content_x, content_y, content_width, content_height;
        content_box(out content_x, out content_y, out content_width, out content_height);
        if (cursor_x < 0 || cursor_y < 0 || cursor_x >= content_width || cursor_y >= content_height)
            return false;

        x = content_x + cursor_x;
        y = content_y + cursor_y;
        return true;
    }

    // the cursor of an Editable relative to the border box of the root, false when there is none
    internal bool cursor_position(out int x, out int y) {
        x = y = 0;
        int cursor_x, cursor_y;
        if (!cursor_in_border_box(out cursor_x, out cursor_y)) return false;

        var root = get_root();
        if (root == null) return false;

        // scrolled out of view
        for (var container = parent; container != null; container = container.parent) {
            translate_coordinates(container, cursor_x, cursor_y, out x, out y);
            int inner_x, inner_y, inner_width, inner_height;
            container.content_box(out inner_x, out inner_y, out inner_width, out inner_height);
            if (
                x < inner_x ||
                y < inner_y ||
                x >= inner_x + inner_width ||
                y >= inner_y + inner_height
            )
                return false;
        }

        translate_coordinates(root, cursor_x, cursor_y, out x, out y);
        return true;
    }

    public void add_controller(EventController controller) {
        EventController.attach(controllers, this, controller);
    }

    public void remove_controller(EventController controller) {
        EventController.detach(controllers, controller);
    }

    public List<EventController> get_controllers() {
        return to_list<EventController>(controllers);
    }

    public EventTarget? get_event_parent() {
        return parent;
    }

    public Widget? get_widget() {
        return this;
    }

    /**
     * The innermost event target at `x`, `y`, relative to the border box of this
     * widget: the widget [method@Widget.pick] finds, or something inside of it
     * such as a span of a [class@Text].
     */
    public virtual EventTarget? pick_target(int x, int y) {
        var picked = pick(x, y);
        if (picked == null || picked == this) return picked;

        int local_x, local_y;
        translate_coordinates(picked, x, y, out local_x, out local_y);
        return picked.pick_target(local_x, local_y);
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
                    if (!visible) release_focus(get_root());
                    queue_resize();
                    break;
            }
        });
    }

    private int box_extra(Orientation orientation) {
        return _margin.along(orientation) + border_and_padding(orientation);
    }

    private int border_and_padding(Orientation orientation) {
        var borders = 0;
        if (border != null) {
            borders = orientation == HORIZONTAL
                ? border.thickness(LEFT) + border.thickness(RIGHT)
                : border.thickness(TOP) + border.thickness(BOTTOM);
        }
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

        if (_layout_manager != null) {
            _layout_manager.measure(this, orientation, content_for_size, out minimum, out natural);
        } else {
            measure_content(orientation, content_for_size, out minimum, out natural);
        }
        minimum = int.max(0, minimum) + extra;
        natural = int.max(minimum, natural + extra);

        var request = orientation == HORIZONTAL ? width_request : height_request;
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
        if (halign != FILL) {
            int minimum, natural;
            measure(HORIZONTAL, -1, out minimum, out natural);
            border_width = int.min(available_width, natural - margin.horizontal());
        }

        var border_height = available_height;
        if (valign != FILL) {
            int minimum, natural;
            measure(VERTICAL, border_width + margin.horizontal(), out minimum, out natural);
            border_height = int.min(available_height, natural - margin.vertical());
        }

        this.x = x + margin.left + halign.offset(available_width - border_width);
        this.y = y + margin.top + valign.offset(available_height - border_height);
        this.width = border_width;
        this.height = border_height;

        var content_width = int.max(0, border_width - border_and_padding(HORIZONTAL));
        var content_height = int.max(0, border_height - border_and_padding(VERTICAL));
        if (_layout_manager != null) {
            _layout_manager.allocate(this, content_width, content_height);
        } else {
            allocate_content(content_width, content_height);
        }
    }

    /**
     * Measures the content box, excluding margin, border and padding. Not used
     * when there is a [property@Widget:layout-manager].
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
     * by calling [method@Widget.allocate] on each of them. Not used when there is
     * a [property@Widget:layout-manager].
     */
    protected virtual void allocate_content(int width, int height) {}

    /**
     * Draws the content box.
     */
    protected virtual void draw_content(Canvas canvas) {}

    /**
     * Emitted to draw the content box. Handlers run before the widget draws its
     * content, so what they draw is behind it. Those connected with
     * `connect_after` draw on top of it.
     *
     * Call [method@Widget.queue_draw] when what a handler draws has changed.
     */
    [Signal (run = "last")]
    public virtual signal void draw(Canvas canvas) {
        draw_content(canvas);
    }

    protected void draw_child(Widget child, Canvas canvas) {
        if (child._parent != this) {
            critical("draw_child called on a widget that is not a child");
            return;
        }
        var border_box = canvas.sub(child.x, child.y, child.width, child.height);
        if (!border_box.is_clipped()) child.draw_box(border_box);
    }

    internal void draw_box(Canvas border_box) {
        if (!visible) return;

        int content_x, content_y, content_width, content_height;
        content_box(out content_x, out content_y, out content_width, out content_height);
        draw(border_box.sub(content_x, content_y, content_width, content_height));

        border_box.draw_border(border);
    }

    // relative to the border box
    internal void content_box(out int x, out int y, out int width, out int height) {
        x = padding.left + (border != null ? border.thickness(LEFT) : 0);
        y = padding.top + (border != null ? border.thickness(TOP) : 0);
        width = this.width - border_and_padding(HORIZONTAL);
        height = this.height - border_and_padding(VERTICAL);
    }

    /**
     * Whether the point `x`, `y`, relative to the border box, is inside this widget.
     */
    public virtual bool contains(int x, int y) {
        return visible && x >= 0 && y >= 0 && x < width && y < height;
    }

    /**
     * The deepest widget at `x`, `y`, relative to the border box of this widget,
     * or null when the point is outside of it. Children are only found inside
     * the content box, where they are drawn, and later children take precedence
     * since they are drawn on top.
     */
    public Widget? pick(int x, int y) {
        if (!contains(x, y)) return null;

        var container = this as Container;
        if (container == null) return this;

        int content_x, content_y, content_width, content_height;
        content_box(out content_x, out content_y, out content_width, out content_height);
        var inner_x = x - content_x;
        var inner_y = y - content_y;
        if (inner_x < 0 || inner_y < 0 || inner_x >= content_width || inner_y >= content_height) {
            return this;
        }

        var children = container.get_children();
        for (unowned List<Widget>? item = children.last(); item != null; item = item.prev) {
            var child = item.data;
            var picked = child.pick(inner_x - child.x, inner_y - child.y);
            if (picked != null) return picked;
        }
        return this;
    }

    // the top left corner of the border box, relative to the border box of the root
    private void origin(out int origin_x, out int origin_y) {
        origin_x = 0;
        origin_y = 0;
        for (unowned Widget widget = this; widget._parent != null; widget = widget._parent) {
            unowned var parent = widget._parent;
            int content_x, content_y, content_width, content_height;
            parent.content_box(out content_x, out content_y, out content_width, out content_height);
            origin_x += widget.x + content_x;
            origin_y += widget.y + content_y;
        }
    }

    /**
     * Translates `x`, `y`, relative to the border box of this widget, to be
     * relative to the border box of `target`. Returns false when the two are not
     * in the same tree.
     */
    public bool translate_coordinates(
        Widget target,
        int x,
        int y,
        out int target_x,
        out int target_y
    ) {
        target_x = x;
        target_y = y;

        unowned Widget root = this;
        while (root._parent != null) root = root._parent;
        unowned Widget target_root = target;
        while (target_root._parent != null) target_root = target_root._parent;
        if (root != target_root) return false;

        int from_x, from_y, to_x, to_y;
        origin(out from_x, out from_y);
        target.origin(out to_x, out to_y);
        target_x = x + from_x - to_x;
        target_y = y + from_y - to_y;
        return true;
    }

    // the terminal the widget is measured and drawn for
    internal Terminal? get_terminal() {
        unowned var top = get_top();
        return top.printing ?? (top as Root)?.terminal;
    }

    internal void set_printing(Terminal? terminal) {
        get_top().printing = terminal;
    }

    internal bool is_printing() {
        return get_top().printing != null;
    }

    private unowned Widget get_top() {
        unowned Widget widget = this;
        while (widget._parent != null) widget = widget._parent;
        return widget;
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
        return get_top() as Root;
    }

    public override void dispose() {
        layout_manager = null;
        EventController.detach_all(controllers);
        base.dispose();
    }
}
