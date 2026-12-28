/**
 * Shows part of a child that is larger than the space there is, scrolled with
 * the mouse wheel, or with the arrow keys, Page Up, Page Down, Home and End
 * while the focus is inside.
 *
 * A viewport without focusable widgets inside can be made
 * [property@Widget:focusable] itself to be scrolled with the keyboard. The focus
 * can move to a widget out of view, call [method@Viewport.scroll_to] when
 * [property@Root:focus-widget] changes to follow it.
 */
public class Glyph.Viewport : Widget, Container {
    private const int WHEEL_STEP = 3;

    private Widget? _child;
    private int _scroll_x = 0;
    private int _scroll_y = 0;
    private int _max_scroll_x = 0;
    private int _max_scroll_y = 0;
    private int view_height = 0;
    // scrolled to on the next layout, when it is known where it is
    private weak Widget? revealed;

    /**
     * Whether the child can be wider than the viewport. Otherwise it gets the
     * width of the viewport, which wrapping text needs to wrap.
     */
    public bool hscroll { get; set; default = false; }

    /**
     * Whether the child can be taller than the viewport.
     */
    public bool vscroll { get; set; default = true; }

    /**
     * The first column of the child shown. Limited to
     * [property@Viewport:max-scroll-x] when the next frame is laid out.
     */
    [CCode (notify=false)]
    public int scroll_x {
        get { return _scroll_x; }
        set {
            if (update_scroll_x(int.max(0, value))) queue_resize();
        }
    }

    /**
     * The first row of the child shown. Limited to
     * [property@Viewport:max-scroll-y] when the next frame is laid out.
     */
    [CCode (notify=false)]
    public int scroll_y {
        get { return _scroll_y; }
        set {
            if (update_scroll_y(int.max(0, value))) queue_resize();
        }
    }

    /**
     * The number of columns of the child that do not fit, as of the last layout.
     */
    public int max_scroll_x {
        get { return _max_scroll_x; }
    }

    /**
     * The number of rows of the child that do not fit, as of the last layout.
     */
    public int max_scroll_y {
        get { return _max_scroll_y; }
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

    public Viewport() {
        Object();
    }

    construct {
        notify["hscroll"].connect(() => queue_resize());
        notify["vscroll"].connect(() => queue_resize());

        var wheel = new ScrollController();
        wheel.scroll.connect((dx, dy) => scroll_by(dx * WHEEL_STEP, dy * WHEEL_STEP));
        add_controller(wheel);

        var keys = new KeyController();
        keys.key_pressed.connect(on_key);
        add_controller(keys);
    }

    /**
     * Scrolls as little as needed to show `widget` with the next frame. Does
     * nothing when it is not inside of the viewport.
     */
    public void scroll_to(Widget widget) {
        revealed = widget;
        queue_resize();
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

    public Widget? get_next_child(Widget child) {
        return null;
    }

    public Widget? get_prev_child(Widget child) {
        return null;
    }

    private bool update_scroll_x(int value) {
        if (_scroll_x == value) return false;
        _scroll_x = value;
        notify_property("scroll-x");
        return true;
    }

    private bool update_scroll_y(int value) {
        if (_scroll_y == value) return false;
        _scroll_y = value;
        notify_property("scroll-y");
        return true;
    }

    // false when there is nothing left to scroll, which leaves the event to a viewport around
    private bool scroll_by(int dx, int dy) {
        var x = (int.min(_scroll_x, _max_scroll_x) + dx).clamp(0, _max_scroll_x);
        var y = (int.min(_scroll_y, _max_scroll_y) + dy).clamp(0, _max_scroll_y);
        if (x == _scroll_x && y == _scroll_y) return false;

        scroll_x = x;
        scroll_y = y;
        return true;
    }

    private bool on_key(KeyEvent event) {
        var modifiers = event.modifiers & ~(Modifiers.CAPS_LOCK | Modifiers.NUM_LOCK);
        if (modifiers != Modifiers.NONE) return false;

        // a row of the last page stays to keep one's place
        var page = int.max(1, view_height - 1);
        switch (event.key) {
            case Key.UP:
                return scroll_by(0, -1);
            case Key.DOWN:
                return scroll_by(0, 1);
            case Key.LEFT:
                return scroll_by(-1, 0);
            case Key.RIGHT:
                return scroll_by(1, 0);
            case Key.PAGE_UP:
                return scroll_by(0, -page);
            case Key.PAGE_DOWN:
                return scroll_by(0, page);
            case Key.HOME:
                return scroll_by(0, -_max_scroll_y);
            case Key.END:
                return scroll_by(0, _max_scroll_y);
            default:
                return false;
        }
    }

    // the width the child gets in a viewport `width` wide
    private int child_width(int width) {
        if (!hscroll) return width;

        int minimum, natural;
        _child.measure(Orientation.HORIZONTAL, -1, out minimum, out natural);
        return int.max(width, natural);
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
        if (_child == null || !_child.visible) return;

        var horizontal = orientation == Orientation.HORIZONTAL;
        if (horizontal) {
            _child.measure(orientation, vscroll ? -1 : for_size, out minimum, out natural);
        } else {
            var width = for_size < 0 ? -1 : child_width(for_size);
            _child.measure(orientation, width, out minimum, out natural);
        }
        if (horizontal ? hscroll : vscroll) minimum = int.min(minimum, 1);
    }

    protected override void allocate_content(int width, int height) {
        var content_width = width;
        var content_height = height;
        if (_child != null && _child.visible) {
            content_width = child_width(width);
            if (vscroll) {
                int minimum, natural;
                _child.measure(Orientation.VERTICAL, content_width, out minimum, out natural);
                content_height = int.max(height, natural);
            }
        }

        var max_x = content_width - width;
        var max_y = content_height - height;
        var x = int.min(_scroll_x, max_x);
        var y = int.min(_scroll_y, max_y);
        _child?.allocate(-x, -y, content_width, content_height);

        // printed at another size, which is not where the user scrolled to
        if (is_printing())
            return;

        var target = revealed;
        revealed = null;
        if (target != null && is_ancestor_of(target) && target.is_drawn()) {
            int content_x, content_y, content_box_width, content_box_height, target_x, target_y;
            content_box(
                out content_x,
                out content_y,
                out content_box_width,
                out content_box_height
            );
            target.translate_coordinates(this, -content_x, -content_y, out target_x, out target_y);

            var to_x = reveal(x, target_x + x, target.width, width).clamp(0, max_x);
            var to_y = reveal(y, target_y + y, target.height, height).clamp(0, max_y);
            if (to_x != x || to_y != y) {
                x = to_x;
                y = to_y;
                _child.allocate(-x, -y, content_width, content_height);
            }
        }

        view_height = height;
        if (_max_scroll_x != max_x) {
            _max_scroll_x = max_x;
            notify_property("max-scroll-x");
        }
        if (_max_scroll_y != max_y) {
            _max_scroll_y = max_y;
            notify_property("max-scroll-y");
        }
        update_scroll_x(x);
        update_scroll_y(y);
    }

    // where to scroll from `scroll` to show `size` cells at `position`, their start if not all fit
    private static int reveal(int scroll, int position, int size, int view) {
        if (position < scroll) return position;
        if (position + size > scroll + view) return int.min(position, position + size - view);
        return scroll;
    }

    protected override void snapshot(Canvas canvas) {
        if (_child != null) snapshot_child(_child, canvas);
    }

    public override void dispose() {
        child = null;
        base.dispose();
    }
}
