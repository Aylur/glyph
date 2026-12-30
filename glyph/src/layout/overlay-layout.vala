/**
 * Places children on top of the first one, which determines the size, by their
 * [property@Widget:halign] and [property@Widget:valign].
 */
public class Glyph.OverlayLayout : LayoutManager {
    protected override LayoutChild? create_layout_child(Widget child) {
        return new OverlayLayoutChild();
    }

    public override void measure(
        Widget widget,
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
        var main = (widget as Container)?.get_children().nth_data(0);
        foreach (var child in visible_children(widget)) {
            if (child != main && !((OverlayLayoutChild)get_layout_child(child)).measure) continue;

            int child_minimum, child_natural;
            child.measure(orientation, for_size, out child_minimum, out child_natural);
            minimum = int.max(minimum, child_minimum);
            natural = int.max(natural, child_natural);
        }
    }

    public override void allocate(Widget widget, int width, int height) {
        foreach (var child in visible_children(widget)) child.allocate(0, 0, width, height);
    }
}

public class Glyph.OverlayLayoutChild : LayoutChild {
    /**
     * Whether the widget is at least as large as this child. Has no effect on the first
     * child, which is always measured.
     */
    public bool measure { get; set; }
}
