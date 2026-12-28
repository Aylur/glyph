/**
 * Arranges children in rows and columns, at the cell set on their
 * [class@GridLayoutChild]. Columns are as wide and rows as tall as their
 * largest child, and grow when one of their children expands. Rows and columns
 * without children take no space, not even for spacing.
 */
public class Glyph.GridLayout : LayoutManager {
    // the rows or the columns
    private class Lines {
        public int first = 0;
        public int spacing;
        public bool homogeneous;
        public int[] minimums = {};
        public int[] naturals = {};
        public bool[] expand = {};
        public bool[] used = {};

        // size of `span` lines from `start` on, including the spacing between them
        public int extent(int[] sizes, int start, int span) {
            var extent = 0;
            var n_used = 0;
            for (int i = start; i < start + span; i++) {
                if (!used[i]) continue;
                extent += sizes[i];
                n_used++;
            }
            return extent + spacing * int.max(0, n_used - 1);
        }

        public int total(int[] sizes) {
            return extent(sizes, 0, sizes.length);
        }

        public int position(int[] sizes, int line) {
            var position = 0;
            for (int i = 0; i < line; i++) {
                if (used[i]) position += sizes[i] + spacing;
            }
            return position;
        }

        // makes `span` lines from `start` on large enough for `size`
        public void require(int[] sizes, int start, int span, int size) {
            var missing = size - extent(sizes, start, span);
            var any_expands = false;
            for (int i = start; i < start + span; i++) any_expands = any_expands || expand[i];

            var n_lines = 0;
            for (int i = start; i < start + span; i++) {
                if (expand[i] || !any_expands) n_lines++;
            }
            for (int i = start; i < start + span && missing > 0; i++) {
                if (any_expands && !expand[i]) continue;
                var share = (missing + n_lines - 1) / n_lines;
                sizes[i] += share;
                missing -= share;
                n_lines--;
            }
        }

        public int[] distribute(int size) {
            var sizes = minimums.copy();
            if (!homogeneous) {
                grow(sizes, naturals, expand, size - total(minimums));
                return sizes;
            }

            var n_used = 0;
            foreach (var line_used in used) {
                if (line_used) n_used++;
            }
            var available = int.max(0, size - spacing * int.max(0, n_used - 1));
            for (int i = 0; i < sizes.length; i++) {
                if (!used[i]) continue;
                sizes[i] = (available + n_used - 1) / n_used;
                available -= sizes[i];
                n_used--;
            }
            return sizes;
        }
    }

    public int column_spacing { get; set; }
    public int row_spacing { get; set; }

    /**
     * Whether all columns have the same width, sharing the whole widget. Cells
     * left over go to the first columns.
     */
    public bool column_homogeneous { get; set; }

    /**
     * Whether all rows have the same height, sharing the whole widget. Cells
     * left over go to the first rows.
     */
    public bool row_homogeneous { get; set; }

    construct {
        notify.connect(() => layout_changed());
    }

    protected override LayoutChild? create_layout_child(Widget child) {
        return new GridLayoutChild();
    }

    private void get_lines(Widget child, Orientation orientation, out int start, out int span) {
        var cell = (GridLayoutChild)get_layout_child(child);
        if (orientation == Orientation.HORIZONTAL) {
            start = cell.column;
            span = int.max(1, cell.column_span);
        } else {
            start = cell.row;
            span = int.max(1, cell.row_span);
        }
    }

    private Lines measure_columns(Widget[] children) {
        return measure_lines(children, Orientation.HORIZONTAL, null, null);
    }

    private Lines measure_rows(Widget[] children, Lines columns, int[] widths) {
        return measure_lines(children, Orientation.VERTICAL, columns, widths);
    }

    private Lines measure_lines(
        Widget[] children,
        Orientation orientation,
        Lines? columns,
        int[]? widths
    ) {
        var horizontal = orientation == Orientation.HORIZONTAL;
        var lines = new Lines();
        lines.spacing = horizontal ? column_spacing : row_spacing;
        lines.homogeneous = horizontal ? column_homogeneous : row_homogeneous;
        if (children.length == 0) return lines;

        int first = int.MAX, last = int.MIN;
        foreach (var child in children) {
            int start, span;
            get_lines(child, orientation, out start, out span);
            first = int.min(first, start);
            last = int.max(last, start + span);
        }
        lines.first = first;
        lines.minimums = new int[last - first];
        lines.naturals = new int[last - first];
        lines.expand = new bool[last - first];
        lines.used = new bool[last - first];

        var minimums = new int[children.length];
        var naturals = new int[children.length];
        for (int i = 0; i < children.length; i++) {
            int start, span;
            get_lines(children[i], orientation, out start, out span);
            start -= first;

            var width = -1;
            if (columns != null) {
                int column, column_span;
                get_lines(children[i], Orientation.HORIZONTAL, out column, out column_span);
                width = columns.extent(widths, column - columns.first, column_span);
            }
            children[i].measure(orientation, width, out minimums[i], out naturals[i]);

            for (int j = start; j < start + span; j++) lines.used[j] = true;
            if (span > 1) continue;
            lines.minimums[start] = int.max(lines.minimums[start], minimums[i]);
            lines.naturals[start] = int.max(lines.naturals[start], naturals[i]);
            if (expands(children[i], orientation)) lines.expand[start] = true;
        }

        // children over several lines only add what the others did not ask for already
        for (int i = 0; i < children.length; i++) {
            int start, span;
            get_lines(children[i], orientation, out start, out span);
            start -= first;
            if (span == 1) continue;

            if (expands(children[i], orientation)) {
                var any_expands = false;
                for (int j = start; j < start + span; j++)
                    any_expands = any_expands || lines.expand[j];
                for (int j = start; j < start + span && !any_expands; j++) lines.expand[j] = true;
            }
            if (lines.homogeneous) {
                // every line gets the size of the largest, so one with an even share is enough
                var gaps = lines.spacing * (span - 1);
                lines.minimums[start] = int.max(
                    lines.minimums[start],
                    (minimums[i] - gaps + span - 1) / span
                );
                lines.naturals[start] = int.max(
                    lines.naturals[start],
                    (naturals[i] - gaps + span - 1) / span
                );
                continue;
            }
            lines.require(lines.minimums, start, span, minimums[i]);
            lines.require(lines.naturals, start, span, naturals[i]);
        }

        var largest_minimum = 0;
        var largest_natural = 0;
        for (int i = 0; i < lines.used.length; i++) {
            lines.naturals[i] = int.max(lines.naturals[i], lines.minimums[i]);
            largest_minimum = int.max(largest_minimum, lines.minimums[i]);
            largest_natural = int.max(largest_natural, lines.naturals[i]);
        }
        for (int i = 0; i < lines.used.length && lines.homogeneous; i++) {
            lines.minimums[i] = largest_minimum;
            lines.naturals[i] = largest_natural;
        }
        return lines;
    }

    public override void measure(
        Widget widget,
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        var children = visible_children(widget);
        var lines = measure_columns(children);
        if (orientation == Orientation.VERTICAL) {
            var widths = for_size >= 0 ? lines.distribute(for_size) : lines.naturals;
            lines = measure_rows(children, lines, widths);
        }
        minimum = lines.total(lines.minimums);
        natural = lines.total(lines.naturals);
    }

    public override void allocate(Widget widget, int width, int height) {
        var children = visible_children(widget);
        var columns = measure_columns(children);
        var widths = columns.distribute(width);
        var rows = measure_rows(children, columns, widths);
        var heights = rows.distribute(height);

        foreach (var child in children) {
            int column, column_span, row, row_span;
            get_lines(child, Orientation.HORIZONTAL, out column, out column_span);
            get_lines(child, Orientation.VERTICAL, out row, out row_span);
            column -= columns.first;
            row -= rows.first;
            child.allocate(
                columns.position(widths, column),
                rows.position(heights, row),
                columns.extent(widths, column, column_span),
                rows.extent(heights, row, row_span)
            );
        }
    }
}

public class Glyph.GridLayoutChild : LayoutChild {
    /**
     * The column the child starts in. The first column in use is at the left
     * edge, whatever its number, which can be negative.
     */
    public int column { get; set; }

    /**
     * The row the child starts in, counted like [property@GridLayoutChild:column].
     */
    public int row { get; set; }

    /**
     * How many columns the child covers.
     */
    public int column_span { get; set; default = 1; }

    /**
     * How many rows the child covers.
     */
    public int row_span { get; set; default = 1; }
}
