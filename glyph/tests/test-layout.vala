string bounds(Glyph.Widget widget) {
    return "%d,%d %dx%d".printf(widget.x, widget.y, widget.width, widget.height);
}

// a box with `layout` holding a text for each of `labels`
Glyph.Box laid_out(Glyph.LayoutManager layout, string[] labels) {
    var box = new Glyph.Box();
    box.layout_manager = layout;
    foreach (var label in labels) box.append(text_of(label));
    return box;
}

Glyph.Widget nth_child(Glyph.Box box, int index) {
    return box.get_children().nth_data(index);
}

void attach(
    Glyph.GridLayout grid,
    Glyph.Widget child,
    int column,
    int row,
    int column_span = 1,
    int row_span = 1
) {
    var cell = (Glyph.GridLayoutChild)grid.get_layout_child(child);
    cell.column = column;
    cell.row = row;
    cell.column_span = column_span;
    cell.row_span = row_span;
}

void add_layout_tests() {
    Test.add_func("/layout/center", () => {
        var terminal = new Glyph.HeadlessTerminal(15, 1);
        var layout = new Glyph.CenterLayout();
        var box = laid_out(layout, { "a", "mid", "right", "unplaced" });
        layout.start_widget = nth_child(box, 0);
        layout.center_widget = nth_child(box, 1);
        layout.end_widget = nth_child(box, 2);
        nth_child(box, 3).visible = false;
        var window = present(terminal, box);
        assert_screen(terminal, "a     mid right");

        // pushed off center by the end
        terminal.resize(11, 1);
        settle();
        assert_screen(terminal, "a  midright");

        layout.center_widget.hexpand = true;
        terminal.resize(15, 1);
        settle();
        assert_cmpstr(bounds(layout.center_widget), EQ, "5,0 5x1");

        // no longer a child
        box.remove(layout.end_widget);
        settle();
        assert_cmpstr(bounds(layout.center_widget), EQ, "1,0 13x1");
        window.close();
    });

    Test.add_func("/layout/fixed", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 4);
        var layout = new Glyph.FixedLayout();
        var box = laid_out(layout, { "one", "two" });
        box.halign = START;
        box.valign = START;
        var first = (Glyph.FixedLayoutChild)layout.get_layout_child(nth_child(box, 0));
        var second = (Glyph.FixedLayoutChild)layout.get_layout_child(nth_child(box, 1));
        first.x = 4;
        second.y = 2;
        var window = present(terminal, box);
        assert_screen(terminal, "    one\n\ntwo\n");
        assert_cmpstr(bounds(box), EQ, "0,0 7x3");

        second.x = 6;
        second.y = 1;
        settle();
        assert_screen(terminal, "    one\n      two\n\n");
        window.close();
    });

    Test.add_func("/layout/grid", () => {
        var terminal = new Glyph.HeadlessTerminal(16, 5);
        var grid = new Glyph.GridLayout();
        grid.column_spacing = 1;
        var box = laid_out(grid, { "a", "bbb", "cc", "d", "a wide one" });
        attach(grid, nth_child(box, 0), 0, 0);
        attach(grid, nth_child(box, 1), 1, 0);
        attach(grid, nth_child(box, 2), 0, 1);
        // columns 2 and 3 and row 2 are empty
        attach(grid, nth_child(box, 3), 4, 1);
        attach(grid, nth_child(box, 4), 0, 3, 2);
        box.halign = START;
        var window = present(terminal, box);
        // the first two columns are widened evenly to 4 and 5 for the last child
        assert_screen(terminal, "a    bbb\ncc         d\na wide one\n\n");
        assert_cmpstr(bounds(box), EQ, "0,0 12x5");

        // now only the column that expands is
        nth_child(box, 1).hexpand = true;
        box.halign = FILL;
        settle();
        assert_screen(terminal, "a  bbb\ncc             d\na wide one\n\n");
        assert_cmpstr(bounds(nth_child(box, 1)), EQ, "3,0 11x1");
        assert_cmpstr(bounds(nth_child(box, 4)), EQ, "0,2 14x1");
        window.close();
    });

    Test.add_func("/layout/grid-lines", () => {
        var terminal = new Glyph.HeadlessTerminal(9, 7);
        var grid = new Glyph.Grid();
        grid.halign = START;
        grid.valign = START;
        grid.lines = new Glyph.Border.single();
        grid.attach(text_of("title"), 0, 0, 2);
        grid.attach(text_of("b"), 2, 0, 1, 2);
        grid.attach(text_of("cc"), 0, 1);
        grid.attach(text_of("d"), 1, 1);
        grid.attach(text_of("e"), 0, 2);
        grid.attach(text_of("ff"), 1, 2);
        var window = present(terminal, grid);
        // the cell without a child has lines around it all the same
        assert_screen(
            terminal,
            "┌─────┬─┐\n│title│b│\n├──┬──┤ │\n│cc│d │ │\n├──┼──┼─┤\n│e │ff│ │\n└──┴──┴─┘"
        );

        // sides that are left out take no space
        grid.lines = new Glyph.Border.single(null, TOP | RIGHT);
        settle();
        assert_screen(terminal, "─────┬─┐\ntitle│b│\n──┬──┤ │\ncc│d │ │\n──┼──┼─┤\ne │ff│ │\n");

        // the inner lines are there without any outer one
        grid.lines = new Glyph.Border.single(null, NONE);
        settle();
        assert_screen(terminal, "title│b\n──┬──┤\ncc│d │\n──┼──┼─\ne │ff│\n\n");
        window.close();
    });

    Test.add_func("/layout/grid-lines-stretched", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 5);
        var grid = new Glyph.Grid();
        grid.lines = new Glyph.Border.single(null, NONE);
        for (int i = 0; i < 4; i++) grid.attach(text_of(i.to_string()), i % 2, i / 2);
        var window = present(terminal, grid);
        // the space after the last row and column stays empty
        assert_screen(terminal, "0│1\n─┼─\n2│3\n\n");

        grid.lines = new Glyph.Border.single(null, RIGHT | BOTTOM);
        settle();
        assert_screen(terminal, "0│1│\n─┼─┤\n2│3│\n─┴─┘\n");
        window.close();
    });

    Test.add_func("/layout/grid-lines-span", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 5);
        var grid = new Glyph.Grid();
        grid.lines =
            (Glyph.Border)Object.new(
                typeof(Glyph.Border),
                top: "^",
                bottom: "v",
                left: "<",
                right: ">",
                bottom_tee: "+"
            );
        grid.attach(text_of("a"), 0, 0);
        grid.attach(text_of("b"), 1, 0);
        grid.attach(text_of("abc"), 0, 1, 2);
        var window = present(terminal, grid);
        assert_screen(terminal, " ^ ^\n<a<b>\n ^+^\n<abc>\n vvv");
        window.close();
    });

    Test.add_func("/layout/grid-inner-lines", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 8);
        var grid = new Glyph.Grid();
        grid.halign = START;
        grid.valign = START;
        grid.lines = new Glyph.Border.single();
        for (int i = 0; i < 8; i++) grid.attach(text_of(i.to_string()), i % 2, i / 2);
        var window = present(terminal, grid);

        grid.inner_lines = HEADER | FOOTER | COLUMNS;
        settle();
        assert_screen(terminal, "┌─┬─┐\n│0│1│\n├─┼─┤\n│2│3│\n│4│5│\n├─┼─┤\n│6│7│\n└─┴─┘");

        // lines go on through the spacing where there are none across
        grid.inner_lines = HEADER;
        grid.column_spacing = 2;
        settle();
        assert_screen(terminal, "┌────┐\n│0  1│\n├────┤\n│2  3│\n│4  5│\n│6  7│\n└────┘\n");
        grid.inner_lines = COLUMNS;
        grid.lines = new Glyph.Border.single(null, NONE);
        grid.row_spacing = 1;
        settle();
        assert_screen(terminal, "0│1\n │\n2│3\n │\n4│5\n │\n6│7\n");
        window.close();
    });

    Test.add_func("/layout/grid-lines-border", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 7);
        var grid = new Glyph.Grid();
        grid.halign = START;
        grid.valign = START;
        grid.lines = new Glyph.Border.single();
        var middle = text_of("e");
        string[] letters = { "a", "b", "c", "d", "", "f", "g", "h", "i" };
        for (int i = 0; i < letters.length; i++)
            grid.attach(i == 4 ? middle : text_of(letters[i]), i % 3, i / 3);
        var window = present(terminal, grid);

        // covers the lines without moving anything
        middle.border = new Glyph.Border.heavy();
        settle();
        assert_screen(terminal, "┌─┬─┬─┐\n│a│b│c│\n├─┏━┓─┤\n│d┃e┃f│\n├─┗━┛─┤\n│g│h│i│\n└─┴─┴─┘");

        // a single side leaves the crossings alone
        middle.border = new Glyph.Border.heavy(null, BOTTOM);
        settle();
        assert_screen(terminal, "┌─┬─┬─┐\n│a│b│c│\n├─┼─┼─┤\n│d│e│f│\n├─┼━┼─┤\n│g│h│i│\n└─┴─┴─┘");

        // it takes room where there is no line to cover
        middle.border = new Glyph.Border.heavy();
        grid.lines = null;
        settle();
        assert_screen(terminal, "ab  c\nd┏━┓f\n ┃e┃\n ┗━┛\ngh  i\n\n");
        window.close();
    });

    Test.add_func("/layout/grid-homogeneous", () => {
        var terminal = new Glyph.HeadlessTerminal(11, 4);
        var grid = new Glyph.GridLayout();
        grid.column_spacing = 1;
        grid.column_homogeneous = true;
        grid.row_homogeneous = true;
        var box = laid_out(grid, { "a", "b", "one two three" });
        attach(grid, nth_child(box, 0), -1, 0);
        attach(grid, nth_child(box, 1), 0, 0);
        attach(grid, nth_child(box, 2), 1, 0, 1, 2);
        ((Glyph.Text)nth_child(box, 2)).wrap = true;
        var window = present(terminal, box);
        assert_cmpstr(bounds(nth_child(box, 0)), EQ, "0,0 3x2");
        assert_cmpstr(bounds(nth_child(box, 1)), EQ, "4,0 3x2");
        assert_cmpstr(bounds(nth_child(box, 2)), EQ, "8,0 3x4");
        // rows are measured for the width of the columns, where the last child takes 4 lines
        int minimum, natural;
        box.measure(VERTICAL, 11, out minimum, out natural);
        assert_cmpint(natural, EQ, 4);
        window.close();
    });

    Test.add_func("/layout/overlay-measure", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var overlay = new Glyph.Overlay();
        overlay.halign = START;
        var label = text_of("label");
        overlay.append(text_of("ab"));
        overlay.append(label);
        var window = present(terminal, overlay);
        assert_cmpint(overlay.width, EQ, 2);

        var layout = (Glyph.OverlayLayout)overlay.layout_manager;
        ((Glyph.OverlayLayoutChild)layout.get_layout_child(label)).measure = true;
        settle();
        assert_cmpint(overlay.width, EQ, 5);
        window.close();
    });

    Test.add_func("/layout/clamp", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 5);
        var text = text_of("aa bb cc dd");
        text.wrap = true;
        var clamp = new Glyph.Clamp() { child = text, maximum_size = 5 };
        clamp.valign = START;
        var window = present(terminal, clamp);
        // as tall as the text is when it wraps at the limit, not at the width of the clamp
        assert_cmpstr(bounds(clamp), EQ, "0,0 10x2");
        assert_cmpstr(bounds(text), EQ, "2,0 5x2");

        terminal.resize(4, 5);
        settle();
        assert_cmpstr(bounds(text), EQ, "0,0 4x4");

        // asks for no more than the limit
        terminal.resize(10, 5);
        clamp.halign = START;
        settle();
        assert_cmpstr(bounds(clamp), EQ, "0,0 5x2");

        // the minimum of the child wins
        text.width_request = 7;
        settle();
        assert_cmpstr(bounds(text), EQ, "0,0 7x2");
        window.close();
    });

    Test.add_func("/layout/clamp-nested", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 6);
        var view = new Glyph.TextView() { text = "1\n2\n3\n4" };
        var rows = new Glyph.Clamp() {
            child = view,
            orientation = VERTICAL,
            maximum_size = 2,
        };
        var columns = new Glyph.Clamp() { child = rows, maximum_size = 4 };
        var window = present(terminal, columns);
        assert_cmpstr(bounds(rows), EQ, "3,0 4x6");
        assert_cmpstr(bounds(view), EQ, "0,2 4x2");
        assert_cmpint(view.max_scroll_y, EQ, 2);

        columns.valign = START;
        settle();
        assert_cmpstr(bounds(columns), EQ, "0,0 10x2");
        window.close();
    });

    Test.add_func("/layout/replace", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var box = laid_out(new Glyph.FixedLayout(), { "ab", "c" });
        var child = nth_child(box, 1);
        var fixed_layout = box.layout_manager;
        ((Glyph.FixedLayoutChild)fixed_layout.get_layout_child(child)).x = 5;
        var window = present(terminal, box);
        assert_screen(terminal, "ab   c\n");

        // settings belong to the layout they were made for
        box.layout_manager = new Glyph.GridLayout();
        attach((Glyph.GridLayout)box.layout_manager, child, 0, 1);
        settle();
        assert_screen(terminal, "ab\nc");

        // free to be used by another widget
        assert_null(fixed_layout.widget);
        box.layout_manager = fixed_layout;
        settle();
        assert_screen(terminal, "cb\n");
        window.close();
    });

    Test.add_func("/layout/box-wrap", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 6);
        var box = new Glyph.Box(HORIZONTAL, 1) { wrap = true };
        foreach (var label in new string[] { "aa", "bb", "cc", "dd" }) box.append(text_of(label));
        var column = new Glyph.Box(VERTICAL);
        var below = text_of("below");
        column.append(box);
        column.append(below);
        var window = present(terminal, column);
        // the first line fits exactly
        assert_screen(terminal, "aa bb cc\n\ndd\nbelow\n\n");

        terminal.resize(7, 6);
        settle();
        assert_screen(terminal, "aa bb\n\ncc dd\nbelow\n\n");

        // expands into what is left of its own line only
        nth_child(box, 1).hexpand = true;
        settle();
        assert_cmpstr(bounds(nth_child(box, 1)), EQ, "3,0 4x1");
        assert_cmpstr(bounds(nth_child(box, 3)), EQ, "3,2 2x1");

        terminal.resize(11, 6);
        settle();
        assert_cmpstr(bounds(box), EQ, "0,0 11x1");
        window.close();
    });

    Test.add_func("/layout/box-wrap-oversized", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 4);
        var box = new Glyph.Box() { wrap = true };
        var text = text_of("aaa bbb");
        text.wrap = true;
        box.append(text_of("x"));
        box.append(text);
        box.append(text_of("y"));
        var window = present(terminal, box);
        // shrinks to the line, which is as tall as the text is at that width
        assert_screen(terminal, "x\naaa\nbbb\ny");
        window.close();
    });

    Test.add_func("/layout/box-wrap-vertical", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var box = new Glyph.Box(VERTICAL) { wrap = true };
        foreach (var label in new string[] { "a", "bbb", "c" }) box.append(text_of(label));
        var window = present(terminal, box);
        assert_screen(terminal, "a  c\nbbb");

        nth_child(box, 2).hexpand = true;
        settle();
        assert_cmpstr(bounds(nth_child(box, 0)), EQ, "0,0 3x1");
        assert_cmpstr(bounds(nth_child(box, 2)), EQ, "3,0 7x1");
        window.close();
    });

    Test.add_func("/layout/box-wrap-homogeneous", () => {
        var terminal = new Glyph.HeadlessTerminal(9, 3);
        var box = new Glyph.Box(HORIZONTAL, 1) { wrap = true, homogeneous = true };
        foreach (var label in new string[] { "a", "bbb", "c" }) box.append(text_of(label));
        var window = present(terminal, box);
        assert_cmpstr(bounds(nth_child(box, 1)), EQ, "5,0 4x1");
        // as wide as those of the full line
        assert_cmpstr(bounds(nth_child(box, 2)), EQ, "0,2 4x1");
        window.close();
    });

    Test.add_func("/layout/grid-homogeneous-gap", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 1);
        var grid = new Glyph.GridLayout();
        grid.column_homogeneous = true;
        var box = laid_out(grid, { "abc", "d" });
        box.halign = START;
        // the column between them has no children and takes no space
        attach(grid, nth_child(box, 0), 0, 0);
        attach(grid, nth_child(box, 1), 2, 0);
        var window = present(terminal, box);
        assert_cmpstr(bounds(box), EQ, "0,0 6x1");
        assert_cmpstr(bounds(nth_child(box, 1)), EQ, "3,0 3x1");
        window.close();
    });
}
