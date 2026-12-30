/**
 * Arranges children in a row or column, or in several with [property@BoxLayout:wrap].
 */
public class Glyph.BoxLayout : LayoutManager, Orientable {
    public Orientation orientation { get; set; }

    /**
     * The cells between children, and between lines with [property@BoxLayout:wrap].
     */
    public int spacing { get; set; }

    /**
     * Whether children all get the same size along
     * [property@Orientable:orientation]. They then fill the widget whether or not they
     * expand, and the first children get the leftover cells.
     */
    public bool homogeneous { get; set; }

    /**
     * Whether children that do not fit at their natural size go on a new line. Children
     * expand within their line, and a line expands when one of its children does across
     * [property@Orientable:orientation].
     */
    public bool wrap { get; set; }

    public BoxLayout(Orientation orientation = HORIZONTAL, int spacing = 0) {
        Object(orientation: orientation, spacing: spacing);
    }

    construct {
        notify.connect(() => layout_changed());
    }

    private int[] share(int count, int size) {
        var sizes = new int[count];
        var available = int.max(0, size - spacing * int.max(0, count - 1));
        for (int i = 0; i < count; i++) {
            sizes[i] = available / (count - i);
            if (available % (count - i) > 0) sizes[i]++;
            available -= sizes[i];
        }
        return sizes;
    }

    // `cross` is the size on the other axis, -1 if unknown
    private int[] distribute(Widget[] children, int size, int cross) {
        if (homogeneous) return share(children.length, size);

        var sizes = new int[children.length];
        var available = size - spacing * int.max(0, children.length - 1);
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

    // the index after the last child of each line
    private int[] break_lines(Widget[] children, int size, out int[] sizes) {
        int[] ends = {};
        sizes = new int[children.length];
        var naturals = new int[children.length];
        var largest = 0;
        for (int i = 0; i < children.length; i++) {
            int minimum;
            children[i].measure(orientation, -1, out minimum, out naturals[i]);
            largest = int.max(largest, naturals[i]);
        }

        if (homogeneous) {
            var fitting = (size + spacing) / int.max(1, largest + spacing);
            var per_line = fitting.clamp(1, int.max(1, children.length));
            // shared by all lines, so that children of a shorter last line are not larger
            var slots = share(per_line, size);
            for (int i = 0; i < children.length; i++) {
                sizes[i] = slots[i % per_line];
                if ((i + 1) % per_line == 0 || i + 1 == children.length) ends += i + 1;
            }
            return ends;
        }

        for (int start = 0; start < children.length;) {
            var end = start + 1;
            var used = naturals[start];
            while (end < children.length && used + spacing + naturals[end] <= size) {
                used += spacing + naturals[end];
                end++;
            }
            var line_sizes = distribute(children[start:end], size, -1);
            for (int i = start; i < end; i++) sizes[i] = line_sizes[i - start];
            ends += end;
            start = end;
        }
        return ends;
    }

    private void measure_lines(
        Widget[] children,
        int[] ends,
        int[] sizes,
        out int[] minimums,
        out int[] naturals,
        out bool[] expand
    ) {
        var across = orientation.opposite();
        minimums = new int[ends.length];
        naturals = new int[ends.length];
        expand = new bool[ends.length];
        for (int line = 0, i = 0; line < ends.length; line++) {
            for (; i < ends[line]; i++) {
                int cmin, cnat;
                children[i].measure(across, sizes[i], out cmin, out cnat);
                minimums[line] = int.max(minimums[line], cmin);
                naturals[line] = int.max(naturals[line], cnat);
                expand[line] = expand[line] || expands(children[i], across);
            }
        }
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
                // the size of a single line is not known from that of all of them
                child.measure(measured, wrap ? -1 : for_size, out cmin, out cnat);
                minimum = homogeneous || wrap ? int.max(minimum, cmin) : minimum + cmin;
                natural = homogeneous ? int.max(natural, cnat) : natural + cnat;
            }
            var gaps = spacing * (children.length - 1);
            if (homogeneous) natural *= children.length;
            natural += gaps;
            if (wrap) return;
            if (homogeneous) minimum *= children.length;
            minimum += gaps;
            return;
        }

        if (wrap && for_size >= 0) {
            int[] child_sizes, minimums, naturals;
            bool[] expand;
            var ends = break_lines(children, for_size, out child_sizes);
            measure_lines(children, ends, child_sizes, out minimums, out naturals, out expand);
            foreach (var size in minimums) minimum += size;
            foreach (var size in naturals) natural += size;
            minimum += spacing * (ends.length - 1);
            natural += spacing * (ends.length - 1);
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
        var horizontal = orientation == HORIZONTAL;
        var size = horizontal ? width : height;
        var cross = horizontal ? height : width;

        int[] sizes, ends, thickness;
        if (wrap) {
            int[] naturals;
            bool[] expand;
            ends = break_lines(children, size, out sizes);
            measure_lines(children, ends, sizes, out thickness, out naturals, out expand);
            var available = cross - spacing * int.max(0, ends.length - 1);
            foreach (var minimum in thickness) available -= minimum;
            grow(thickness, naturals, expand, available);
        } else {
            sizes = distribute(children, size, cross);
            ends = { children.length };
            thickness = { cross };
        }

        int line_pos = 0;
        for (int line = 0, i = 0; line < ends.length; line++) {
            int pos = 0;
            for (; i < ends[line]; i++) {
                if (horizontal) {
                    children[i].allocate(pos, line_pos, sizes[i], thickness[line]);
                } else {
                    children[i].allocate(line_pos, pos, thickness[line], sizes[i]);
                }
                pos += sizes[i] + spacing;
            }
            line_pos += thickness[line] + spacing;
        }
    }
}
