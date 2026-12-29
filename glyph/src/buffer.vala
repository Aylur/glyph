namespace Glyph {
    internal delegate void MoveCursorFunc(StringBuilder sb, int x, int y);

    internal struct Cell {
        // null marks a cell covered by a wide grapheme to its left, such as the right half of 日
        public string? grapheme;
        public int width;
        public Style? style;
        // the URL of a hyperlink (OSC 8) the cell is part of
        public string? link;

        public bool equal(Cell other) {
            return (
                grapheme == other.grapheme &&
                width == other.width &&
                link == other.link &&
                Style.same(style, other.style)
            );
        }
    }

    internal class Buffer {
        public int width { get; private set; }
        public int height { get; private set; }
        public Cell[] cells;

        // whether the terminal segments grapheme clusters (mode 2027), which decides cell widths
        public bool graphemes;
        // decides how colors are written
        public unowned Terminal? terminal;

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
                cells[i] = { " ", 1, null, null };
            }
        }

        public void set(
            int x,
            int y,
            string grapheme,
            int grapheme_width,
            Style? style,
            string? link = null
        ) {
            if (x < 0 || y < 0 || x + grapheme_width > width || y >= height) return;

            // what is left of a wide grapheme that is only partly covered becomes spaces,
            // like on a terminal, instead of half a grapheme
            var row = y * width;
            if (x > 0 && cells[row + x].grapheme == null) {
                var owner = x - 1;
                while (owner > 0 && cells[row + owner].grapheme == null) owner--;
                for (int i = owner; i < x; i++) blank(row + i);
            }
            for (int i = x + grapheme_width; i < width && cells[row + i].grapheme == null; i++)
                blank(row + i);

            cells[y * width + x] = { grapheme, grapheme_width, style, link };
            for (int i = 1; i < grapheme_width; i++) {
                cells[y * width + x + i] = { null, 0, style, link };
            }
        }

        private void blank(int index) {
            cells[index].grapheme = " ";
            cells[index].width = 1;
        }

        // a URL is written inside an escape sequence, which control characters would end
        private static string link_target(string link) {
            var sb = new StringBuilder();
            unichar c;
            for (int i = 0; link.get_next_char(ref i, out c);) {
                if (!is_control(c)) sb.append_unichar(c);
            }
            return sb.str;
        }

        /**
         * Appends the cells that differ from previous to `sb`, or every cell when
         * `previous` is NULL or has different dimensions. Cursor addressing is left
         * to `move_cursor` since it depends on how the frame is placed on screen.
         * With `reset` the terminal is known to have the default style, so cells
         * without a style need no SGR.
         */
        public void diff(
            Buffer? previous,
            StringBuilder sb,
            MoveCursorFunc move_cursor,
            bool reset = false
        ) {
            var full = previous == null || previous.width != width || previous.height != height;
            Style? current_style = null;
            var style_written = reset;
            string? current_link = null;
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
                        sb.append(Style.sgr(cell.style, terminal));
                        current_style = cell.style;
                        style_written = true;
                    }
                    if (cell.link != current_link) {
                        sb.append_printf(
                            "\x1b]8;;%s\x1b\\",
                            cell.link != null ? link_target(cell.link) : ""
                        );
                        current_link = cell.link;
                    }
                    // a terminal advancing less than `cell.width` for a cluster of several
                    // characters would leave the rest of its cells as they were, so they are erased
                    if (cell.width > 1 && cell.grapheme.char_count() > 1) {
                        sb.append_printf("\x1b[%dX", cell.width);
                    }
                    sb.append(cell.grapheme);
                    // terminals disagree on how far a cluster of several characters advances,
                    // such as 👨‍👩‍👧, so the next cell is positioned explicitly
                    cursor_x = cell.grapheme.char_count() > 1 ? -1 : x + cell.width;
                    cursor_y = y;
                }
            }

            // a link left open would carry over to whatever the terminal writes next
            if (current_link != null)
                sb.append("\x1b]8;;\x1b\\");
        }
    }
}
