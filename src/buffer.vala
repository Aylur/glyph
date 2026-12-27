namespace Glyph {
    internal delegate void MoveCursorFunc(StringBuilder sb, int x, int y);

    internal struct Cell {
        // null marks a cell covered by a wide grapheme to its left
        public string? grapheme;
        public int width;
        public Style? style;

        public bool equal(Cell other) {
            return (
                grapheme == other.grapheme && width == other.width && Style.same(style, other.style)
            );
        }
    }

    internal class Buffer {
        public int width { get; private set; }
        public int height { get; private set; }
        public Cell[] cells;

        // whether the terminal segments grapheme clusters (mode 2027), which decides cell widths
        public bool graphemes;

        public Buffer(int width, int height) {
            resize(width, height);
        }

        public void resize(int width, int height) {
            this.width = width;
            this.height = height;
            cells = new Cell[width * height];
            clear();
        }

        public void clear() {
            for (int i = 0; i < cells.length; i++) {
                cells[i] = { " ", 1, null };
            }
        }

        public void set(int x, int y, string grapheme, int grapheme_width, Style? style) {
            if (x < 0 || y < 0 || x + grapheme_width > width || y >= height) return;

            cells[y * width + x] = { grapheme, grapheme_width, style };
            for (int i = 1; i < grapheme_width; i++) {
                cells[y * width + x + i] = { null, 0, style };
            }
        }

        /**
         * Appends the cells that differ from previous to `sb`, or every cell when
         * `previous` is NULL or has different dimensions. Cursor addressing is left
         * to `move_cursor` since it depends on how the frame is placed on screen.
         */
        public void diff(Buffer? previous, StringBuilder sb, MoveCursorFunc move_cursor) {
            var full = previous == null || previous.width != width || previous.height != height;
            Style? current_style = null;
            var style_written = false;
            int cursor_x = -1, cursor_y = -1;

            for (int y = 0; y < height; y++) {
                for (int x = 0; x < width; x++) {
                    unowned Cell cell = cells[y * width + x];
                    if (cell.grapheme == null) continue;
                    if (!full && cell.equal(previous.cells[y * width + x])) continue;

                    if (cursor_x != x || cursor_y != y) {
                        move_cursor(sb, x, y);
                    }
                    if (!style_written || !Style.same(cell.style, current_style)) {
                        sb.append(Style.sgr(cell.style));
                        current_style = cell.style;
                        style_written = true;
                    }
                    sb.append(cell.grapheme);
                    cursor_x = x + cell.width;
                    cursor_y = y;
                }
            }
        }
    }
}
