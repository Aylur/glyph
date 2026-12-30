/**
 * Arranges up to three children in a row or column:
 *
 *  - [property@CenterLayout:start-widget]: at the start
 *  - [property@CenterLayout:center-widget]: in the middle, as long as the others leave enough space
 *  - [property@CenterLayout:end-widget]: at the end
 *
 * The center widget is the last to shrink. Other children are not placed.
 */
public class Glyph.CenterLayout : LayoutManager, Orientable {
    private WeakRef start = WeakRef(null);
    private WeakRef center = WeakRef(null);
    private WeakRef end = WeakRef(null);

    public Orientation orientation { get; set; }

    [CCode (notify=false)]
    public Widget? start_widget {
        owned get { return (Widget?)start.get(); }
        set {
            if (start.get() == value) return;
            start.set(value);
            notify_property("start-widget");
        }
    }

    [CCode (notify=false)]
    public Widget? center_widget {
        owned get { return (Widget?)center.get(); }
        set {
            if (center.get() == value) return;
            center.set(value);
            notify_property("center-widget");
        }
    }

    [CCode (notify=false)]
    public Widget? end_widget {
        owned get { return (Widget?)end.get(); }
        set {
            if (end.get() == value) return;
            end.set(value);
            notify_property("end-widget");
        }
    }

    public CenterLayout(Orientation orientation = HORIZONTAL) {
        Object(orientation: orientation);
    }

    construct {
        notify.connect(() => layout_changed());
    }

    // start, center and end, null for those that take no space
    private Widget?[] get_children(Widget widget) {
        Widget?[] children = { start_widget, center_widget, end_widget };
        for (int i = 0; i < 3; i++) {
            if (children[i] != null && (children[i].parent != widget || !children[i].visible))
                children[i] = null;
        }
        return children;
    }

    // `cross` is the size on the other axis, -1 if unknown
    private void measure_children(
        Widget?[] children,
        int cross,
        out int[] minimums,
        out int[] naturals
    ) {
        minimums = new int[3];
        naturals = new int[3];
        for (int i = 0; i < 3; i++) {
            children[i]?.measure(orientation, cross, out minimums[i], out naturals[i]);
        }
    }

    private int[] distribute(Widget?[] children, int size, int cross) {
        int[] sizes, naturals;
        measure_children(children, cross, out sizes, out naturals);

        var available = int.max(0, size - sizes[0] - sizes[1] - sizes[2]);
        var extra = int.min(available, naturals[1] - sizes[1]);
        sizes[1] += extra;
        grow(sizes, naturals, { false, false, false }, available - extra);

        if (children[1] != null && expands(children[1], orientation))
            sizes[1] = int.max(sizes[1], size - 2 * int.max(sizes[0], sizes[2]));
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
        var children = get_children(widget);

        if (measured == orientation) {
            int[] minimums, naturals;
            measure_children(children, for_size, out minimums, out naturals);
            minimum = minimums[0] + minimums[1] + minimums[2];
            natural = children[1] != null
                ? naturals[1] + 2 * int.max(naturals[0], naturals[2])
                : naturals[0] + naturals[2];
            return;
        }

        int[]? sizes = for_size >= 0 ? distribute(children, for_size, -1) : null;
        for (int i = 0; i < 3; i++) {
            if (children[i] == null) continue;
            int child_minimum, child_natural;
            children[i].measure(
                measured,
                sizes != null ? sizes[i] : -1,
                out child_minimum,
                out child_natural
            );
            minimum = int.max(minimum, child_minimum);
            natural = int.max(natural, child_natural);
        }
    }

    public override void allocate(Widget widget, int width, int height) {
        var horizontal = orientation == HORIZONTAL;
        var size = horizontal ? width : height;
        var children = get_children(widget);
        var sizes = distribute(children, size, horizontal ? height : width);

        // off center when one side needs the space, and past the end when there is too little
        var last = int.max(sizes[0] + sizes[1], size - sizes[2]);
        var middle = int.max(sizes[0], int.min((size - sizes[1]) / 2, last - sizes[1]));
        int[] positions = { 0, middle, last };
        for (int i = 0; i < 3; i++) {
            if (horizontal) {
                children[i]?.allocate(positions[i], 0, sizes[i], height);
            } else {
                children[i]?.allocate(0, positions[i], width, sizes[i]);
            }
        }
    }
}
