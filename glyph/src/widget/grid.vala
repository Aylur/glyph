/**
 * The lines a [class@Grid] has between its cells.
 */
[Flags]
public enum Glyph.GridLines {
    NONE = 0,

    /**
     * Between all rows.
     */
    ROWS,

    /**
     * Between all columns.
     */
    COLUMNS,

    /**
     * Below the first row.
     */
    HEADER,

    /**
     * Above the last row.
     */
    FOOTER,

    ALL = 15,
}

/**
 * Arranges children in rows and columns with a [class@GridLayout], optionally
 * with lines around the cells.
 */
public class Glyph.Grid : Container {
    private GridLayout layout = new GridLayout();

    /**
     * Characters of the lines between and around the cells, null for none.
     * [property@Border:sides] are the outer ones. The lines between rows are
     * drawn like the top one and those between columns like the left one, see
     * [property@Grid:inner-lines].
     *
     * Each line takes the place of the spacing between two cells. The border of
     * a child covers the lines around its cell instead of taking room inside of
     * it, unless there is a margin in between.
     */
    [CCode (notify=false)]
    public Border? lines {
        get { return layout.border; }
        set {
            if (layout.border == value) return;
            layout.border = value;
            notify_property("lines");
        }
    }

    /**
     * Which of the [property@Grid:lines] between cells are drawn, all of them
     * by default. There is spacing in place of the others.
     */
    [CCode (notify=false)]
    public GridLines inner_lines {
        get { return layout.inner_lines; }
        set {
            if (layout.inner_lines == value) return;
            layout.inner_lines = value;
            notify_property("inner-lines");
        }
    }

    [CCode (notify=false)]
    public int column_spacing {
        get { return layout.column_spacing; }
        set {
            if (layout.column_spacing == value) return;
            layout.column_spacing = value;
            notify_property("column-spacing");
        }
    }

    [CCode (notify=false)]
    public int row_spacing {
        get { return layout.row_spacing; }
        set {
            if (layout.row_spacing == value) return;
            layout.row_spacing = value;
            notify_property("row-spacing");
        }
    }

    /**
     * See [property@GridLayout:column-homogeneous].
     */
    [CCode (notify=false)]
    public bool column_homogeneous {
        get { return layout.column_homogeneous; }
        set {
            if (layout.column_homogeneous == value) return;
            layout.column_homogeneous = value;
            notify_property("column-homogeneous");
        }
    }

    /**
     * See [property@GridLayout:row-homogeneous].
     */
    [CCode (notify=false)]
    public bool row_homogeneous {
        get { return layout.row_homogeneous; }
        set {
            if (layout.row_homogeneous == value) return;
            layout.row_homogeneous = value;
            notify_property("row-homogeneous");
        }
    }

    construct {
        layout_manager = layout;
    }

    /**
     * Adds `child` at a cell, or moves it there when it is a child already.
     */
    public void attach(Widget child, int column, int row, int column_span = 1, int row_span = 1) {
        var cell = (GridLayoutChild)layout.get_layout_child(child);
        cell.column = column;
        cell.row = row;
        cell.column_span = column_span;
        cell.row_span = row_span;
        if (child.parent != this) insert_child(child);
    }

    // whether a line goes along the top of a cell, which it does not inside of a child over several
    // rows
    private bool line_above(int row, int column) {
        var cells = layout.cells;
        if (column < 0 || column >= cells.length[1]) return false;
        if (row == 0 || row == cells.length[0]) return true;
        if (!layout.row_drawn[row]) return false;
        return cells[row, column] == null || cells[row, column] != cells[row - 1, column];
    }

    private bool line_left_of(int row, int column) {
        var cells = layout.cells;
        if (row < 0 || row >= cells.length[0]) return false;
        if (column == 0 || column == cells.length[1]) return true;
        if (!layout.column_drawn[column]) return false;
        return cells[row, column] == null || cells[row, column] != cells[row, column - 1];
    }

    private static string junction(Border lines, bool up, bool right, bool down, bool left) {
        if (up && right && down && left) return lines.cross;
        if (right && down && left) return lines.top_tee;
        if (up && right && left) return lines.bottom_tee;
        if (up && right && down) return lines.left_tee;
        if (up && down && left) return lines.right_tee;
        if (right && down) return lines.top_left;
        if (down && left) return lines.top_right;
        if (up && right) return lines.bottom_left;
        return lines.bottom_right;
    }

    private void draw_lines(Canvas canvas, Border lines) {
        var xs = layout.column_lines;
        var ys = layout.row_lines;
        var last_row = ys.length - 1;
        var last_column = xs.length - 1;

        for (int row = 0; row <= last_row; row++) {
            var outer_row = row == 0 || row == last_row;
            var gap_height = outer_row || layout.row_drawn[row] ? 1 : row_spacing;
            var horizontal = row == last_row ? lines.bottom : lines.top;

            for (int column = 0; column <= last_column; column++) {
                var outer_column = column == 0 || column == last_column;
                var gap_width = outer_column || layout.column_drawn[column] ? 1 : column_spacing;
                var vertical = column == last_column ? lines.right : lines.left;

                var up = line_left_of(row - 1, column);
                var right = line_above(row, column);
                var down = line_left_of(row, column);
                var left = line_above(row, column - 1);

                // where the gaps cross
                var x = xs[column];
                var y = ys[row];
                if ((up || down) && (left || right)) {
                    canvas.set_cell(x, y, junction(lines, up, right, down, left), lines.style);
                } else if (left && right) {
                    canvas.fill(x, y, gap_width, 1, horizontal, lines.style);
                } else if (up && down) {
                    canvas.repeat(Orientation.VERTICAL, x, y, 1, gap_height, vertical, lines.style);
                }

                x += gap_width;
                y += gap_height;
                if (right) {
                    canvas.fill(x, ys[row], xs[column + 1] - x, 1, horizontal, lines.style);
                }
                if (down) {
                    canvas.repeat(
                        Orientation.VERTICAL,
                        xs[column],
                        y,
                        1,
                        ys[row + 1] - y,
                        vertical,
                        lines.style
                    );
                }
            }
        }
    }

    protected override void snapshot(Canvas canvas) {
        if (lines != null && layout_manager == layout && layout.cells.length[0] > 0)
            draw_lines(canvas, lines);
        base.snapshot(canvas);
    }
}
