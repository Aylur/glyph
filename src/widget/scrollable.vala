/**
 * A widget that shows part of something larger than itself. It scrolls on its
 * own, and tells others such as a scrollbar what part that is.
 */
public interface Glyph.Scrollable : Widget {
    /**
     * The first column shown. Limited to [property@Scrollable:max-scroll-x] when
     * the next frame is laid out.
     */
    public abstract int scroll_x { get; set; }

    /**
     * The first row shown. Limited to [property@Scrollable:max-scroll-y] when the
     * next frame is laid out.
     */
    public abstract int scroll_y { get; set; }

    /**
     * The number of columns that do not fit, as of the last layout.
     */
    public abstract int max_scroll_x { get; }

    /**
     * The number of rows that do not fit, as of the last layout.
     */
    public abstract int max_scroll_y { get; }

    /**
     * The number of columns shown at a time, as of the last layout.
     */
    public abstract int view_width { get; }

    /**
     * The number of rows shown at a time, as of the last layout.
     */
    public abstract int view_height { get; }
}

/**
 * Holds the properties of a [iface@Scrollable] and notifies when they change.
 */
internal class Glyph.ScrollState {
    private unowned Scrollable widget;

    public int x = 0;
    public int y = 0;
    public int max_x = 0;
    public int max_y = 0;
    public int width = 0;
    public int height = 0;

    public ScrollState(Scrollable widget) {
        this.widget = widget;
    }

    private bool update(ref int field, int value, string property) {
        if (field == value) return false;
        field = value;
        widget.notify_property(property);
        return true;
    }

    // these return whether anything is different

    public bool move_x(int x) {
        return update(ref this.x, x, "scroll-x");
    }

    public bool move_y(int y) {
        return update(ref this.y, y, "scroll-y");
    }

    public bool resize(int width, int height) {
        var wider = update(ref this.width, width, "view-width");
        var taller = update(ref this.height, height, "view-height");
        return wider || taller;
    }

    public void limit(int max_x, int max_y) {
        update(ref this.max_x, max_x, "max-scroll-x");
        update(ref this.max_y, max_y, "max-scroll-y");
    }

    // where scrolling by `dx` and `dy` leads, false when there is nothing left to scroll
    public bool step(int dx, int dy, out int x, out int y) {
        var from_x = int.min(this.x, max_x);
        var from_y = int.min(this.y, max_y);
        x = (from_x + dx).clamp(0, max_x);
        y = (from_y + dy).clamp(0, max_y);
        return x != from_x || y != from_y;
    }
}
