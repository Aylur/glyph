/**
 * Places children at fixed positions in their natural size.
 */
public class Glyph.FixedLayout : LayoutManager {
    protected override LayoutChild? create_layout_child(Widget child) {
        return new FixedLayoutChild();
    }

    private static void natural_size(Widget child, out int width, out int height) {
        int minimum;
        child.measure(Orientation.HORIZONTAL, -1, out minimum, out width);
        child.measure(Orientation.VERTICAL, width, out minimum, out height);
    }

    public override void measure(
        Widget widget,
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        natural = 0;
        foreach (var child in visible_children(widget)) {
            var position = (FixedLayoutChild)get_layout_child(child);
            int width, height;
            natural_size(child, out width, out height);
            natural = int.max(
                natural,
                orientation == Orientation.HORIZONTAL ? position.x + width : position.y + height
            );
        }
        minimum = natural;
    }

    public override void allocate(Widget widget, int width, int height) {
        foreach (var child in visible_children(widget)) {
            var position = (FixedLayoutChild)get_layout_child(child);
            int child_width, child_height;
            natural_size(child, out child_width, out child_height);
            child.allocate(position.x, position.y, child_width, child_height);
        }
    }
}

public class Glyph.FixedLayoutChild : LayoutChild {
    /**
     * Column of the top left corner of the child, including its margin.
     */
    public int x { get; set; }

    /**
     * Row of the top left corner of the child, including its margin.
     */
    public int y { get; set; }
}
