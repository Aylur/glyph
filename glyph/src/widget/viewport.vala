/**
 * Shows part of a child that is larger than the space there is, scrolled with
 * the mouse wheel, or with the arrow keys, Page Up, Page Down, Home and End
 * while the focus is inside. The arrow keys do not scroll while an
 * [iface@Editable] has focus, where they move the cursor.
 *
 * A viewport without focusable widgets inside can be made
 * [property@Widget:focusable] itself to be scrolled with the keyboard. The focus
 * can move to a widget out of view, call [method@Viewport.scroll_to] when
 * [property@Root:focus-widget] changes to follow it.
 */
public class Glyph.Viewport : Container, Scrollable {
    private const int WHEEL_STEP = 3;

    private ScrollState scroll_state;
    // scrolled to on the next layout, when it is known where it is
    private weak Widget? revealed;
    // whether to show only the cursor of `revealed`
    private bool reveal_cursor = false;

    /**
     * Whether the child can be wider than the viewport. Otherwise it gets the
     * width of the viewport, which wrapping text needs to wrap.
     */
    public bool hscroll { get; set; default = false; }

    /**
     * Whether the child can be taller than the viewport.
     */
    public bool vscroll { get; set; default = true; }

    [CCode (notify=false)]
    public int scroll_x {
        get { return scroll_state.x; }
        set {
            if (scroll_state.move_x(int.max(0, value))) queue_resize();
        }
    }

    [CCode (notify=false)]
    public int scroll_y {
        get { return scroll_state.y; }
        set {
            if (scroll_state.move_y(int.max(0, value))) queue_resize();
        }
    }

    public int max_scroll_x {
        get { return scroll_state.max_x; }
    }

    public int max_scroll_y {
        get { return scroll_state.max_y; }
    }

    public int view_width {
        get { return scroll_state.width; }
    }

    public int view_height {
        get { return scroll_state.height; }
    }

    public Widget? child {
        get { return first_child; }
        set { replace_child(value); }
    }

    construct {
        scroll_state = new ScrollState(this);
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
        reveal_cursor = false;
        queue_resize();
    }

    internal void scroll_to_cursor(Widget widget) {
        // the whole widget is asked for already
        if (revealed == widget && !reveal_cursor)
            return;
        revealed = widget;
        reveal_cursor = true;
        queue_resize();
    }

    public override void insert_child(Widget child, Widget? before = null) {
        this.child = child;
    }

    public override void remove_child(Widget child) {
        if (this.child == child) this.child = null;
    }

    // false when there is nothing left to scroll, which leaves the event to a viewport around
    private bool scroll_by(int dx, int dy) {
        int x, y;
        if (!scroll_state.step(dx, dy, out x, out y)) return false;

        scroll_x = x;
        scroll_y = y;
        return true;
    }

    private bool on_key(KeyEvent event) {
        var modifiers = event.modifiers & ~(Modifiers.CAPS_LOCK | Modifiers.NUM_LOCK);
        if (modifiers != Modifiers.NONE) return false;

        // also when the cursor cannot move any further, which should not scroll it away
        var arrow =
            event.key == Key.UP ||
            event.key == Key.DOWN ||
            event.key == Key.LEFT ||
            event.key == Key.RIGHT;
        if (arrow && get_root()?.focus_widget is Editable) return false;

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
                return scroll_by(0, -max_scroll_y);
            case Key.END:
                return scroll_by(0, max_scroll_y);
            default:
                return false;
        }
    }

    // the width the child gets in a viewport `width` wide
    private int child_width(int width) {
        if (!hscroll) return width;

        int minimum, natural;
        child.measure(Orientation.HORIZONTAL, -1, out minimum, out natural);
        return int.max(width, natural);
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
        if (child == null || !child.visible) return;

        var horizontal = orientation == Orientation.HORIZONTAL;
        if (horizontal) {
            child.measure(orientation, vscroll ? -1 : for_size, out minimum, out natural);
        } else {
            var width = for_size < 0 ? -1 : child_width(for_size);
            child.measure(orientation, width, out minimum, out natural);
        }
        if (horizontal ? hscroll : vscroll) minimum = int.min(minimum, 1);
    }

    protected override void allocate_content(int width, int height) {
        var content_width = width;
        var content_height = height;
        if (child != null && child.visible) {
            content_width = child_width(width);
            if (vscroll) {
                int minimum, natural;
                child.measure(Orientation.VERTICAL, content_width, out minimum, out natural);
                content_height = int.max(height, natural);
            }
        }

        var max_x = content_width - width;
        var max_y = content_height - height;
        var x = int.min(scroll_x, max_x);
        var y = int.min(scroll_y, max_y);
        child?.allocate(-x, -y, content_width, content_height);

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

            var target_width = target.width;
            var target_height = target.height;
            int cursor_x = 0, cursor_y = 0;
            if (reveal_cursor && target.cursor_in_border_box(out cursor_x, out cursor_y)) {
                target_x += cursor_x;
                target_y += cursor_y;
                target_width = target_height = 1;
            }

            var to_x = reveal(x, target_x + x, target_width, width).clamp(0, max_x);
            var to_y = reveal(y, target_y + y, target_height, height).clamp(0, max_y);
            if (to_x != x || to_y != y) {
                x = to_x;
                y = to_y;
                child.allocate(-x, -y, content_width, content_height);
            }
        }

        scroll_state.resize(width, height);
        scroll_state.limit(max_x, max_y);
        scroll_state.move_x(x);
        scroll_state.move_y(y);
    }

    // where to scroll from `scroll` to show `size` cells at `position`, their start if not all fit
    private static int reveal(int scroll, int position, int size, int view) {
        if (position < scroll) return position;
        if (position + size > scroll + view) return int.min(position, position + size - view);
        return scroll;
    }
}
