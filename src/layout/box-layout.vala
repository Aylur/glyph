/**
 * Arranges children in a single row or column.
 */
public class Glyph.BoxLayout : LayoutManager {
    public Orientation orientation { get; set; }
    public int spacing { get; set; }

    /**
     * Whether children all get the same size along
     * [property@BoxLayout:orientation], sharing the whole widget no matter which
     * of them expand. Cells left over go to the first children.
     */
    public bool homogeneous { get; set; }

    public BoxLayout(Orientation orientation = Orientation.HORIZONTAL, int spacing = 0) {
        Object(orientation: orientation, spacing: spacing);
    }

    construct {
        notify.connect(() => layout_changed());
    }

    // `cross` is the size on the other axis, -1 if unknown
    private int[] distribute(Widget[] children, int size, int cross) {
        var sizes = new int[children.length];
        var available = size - spacing * int.max(0, children.length - 1);

        if (homogeneous) {
            available = int.max(0, available);
            for (int i = 0; i < children.length; i++) {
                sizes[i] = available / (children.length - i);
                if (available % (children.length - i) > 0) sizes[i]++;
                available -= sizes[i];
            }
            return sizes;
        }

        var naturals = new int[children.length];
        var expand = new bool[children.length];
        for (int i = 0; i < children.length; i++) {
            children[i].measure(orientation, cross, out sizes[i], out naturals[i]);
            expand[i] = expands(children[i], orientation);
            available -= sizes[i];
        }
        grow(sizes, naturals, expand, available);
        return sizes;
    }

    public override void measure(
        Widget widget,
        Orientation measured,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
        var children = visible_children(widget);
        if (children.length == 0) return;

        if (measured == orientation) {
            foreach (var child in children) {
                int cmin, cnat;
                child.measure(measured, for_size, out cmin, out cnat);
                if (homogeneous) {
                    minimum = int.max(minimum, cmin);
                    natural = int.max(natural, cnat);
                } else {
                    minimum += cmin;
                    natural += cnat;
                }
            }
            if (homogeneous) {
                minimum *= children.length;
                natural *= children.length;
            }
            var gaps = spacing * (children.length - 1);
            minimum += gaps;
            natural += gaps;
            return;
        }

        int[]? sizes = for_size >= 0 ? distribute(children, for_size, -1) : null;
        for (int i = 0; i < children.length; i++) {
            int cmin, cnat;
            children[i].measure(measured, sizes != null ? sizes[i] : -1, out cmin, out cnat);
            minimum = int.max(minimum, cmin);
            natural = int.max(natural, cnat);
        }
    }

    public override void allocate(Widget widget, int width, int height) {
        var children = visible_children(widget);
        var horizontal = orientation == Orientation.HORIZONTAL;
        var sizes = distribute(children, horizontal ? width : height, horizontal ? height : width);

        int pos = 0;
        for (int i = 0; i < children.length; i++) {
            if (horizontal) {
                children[i].allocate(pos, 0, sizes[i], height);
            } else {
                children[i].allocate(0, pos, width, sizes[i]);
            }
            pos += sizes[i] + spacing;
        }
    }
}
