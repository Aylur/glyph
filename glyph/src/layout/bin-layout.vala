/**
 * Gives each child the whole widget. The widget is as large as its largest child.
 */
public class Glyph.BinLayout : LayoutManager {
    public override void measure(
        Widget widget,
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
        foreach (var child in visible_children(widget)) {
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
