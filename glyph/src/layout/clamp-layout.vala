/**
 * Limits the size of the children along [property@ClampLayout:orientation]. When
 * the widget is larger they are in the middle of it.
 */
public class Glyph.ClampLayout : LayoutManager {
    /**
     * The direction the size is limited in.
     */
    public Orientation orientation { get; set; }

    /**
     * The size in cells the children get at most, -1 for no limit. Those with a
     * larger minimum size get that instead.
     */
    public int maximum_size { get; set; default = -1; }

    construct {
        notify["orientation"].connect(() => layout_changed());
        notify["maximum-size"].connect(() => layout_changed());
    }

    // `for_size` is on the opposite axis
    private int clamp_size(Widget child, int size, int for_size) {
        if (maximum_size < 0 || size <= maximum_size) return size;

        int minimum, natural;
        child.measure(orientation, for_size, out minimum, out natural);
        return int.min(size, int.max(maximum_size, minimum));
    }

    public override void measure(
        Widget widget,
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
        foreach (var child in visible_children(widget)) {
            var along = orientation == this.orientation;
            var child_for_size = along ? for_size : clamp_size(child, for_size, -1);
            int child_minimum, child_natural;
            child.measure(orientation, child_for_size, out child_minimum, out child_natural);
            if (along) child_natural = clamp_size(child, child_natural, for_size);
            minimum = int.max(minimum, child_minimum);
            natural = int.max(natural, child_natural);
        }
    }

    public override void allocate(Widget widget, int width, int height) {
        foreach (var child in visible_children(widget)) {
            if (orientation == Orientation.HORIZONTAL) {
                var size = clamp_size(child, width, -1);
                child.allocate((width - size) / 2, 0, size, height);
            } else {
                var size = clamp_size(child, height, width);
                child.allocate(0, (height - size) / 2, width, size);
            }
        }
    }
}
