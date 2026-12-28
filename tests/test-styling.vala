void add_styling_tests() {
    Test.add_func("/styling/tabs", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 3);
        var text = text_of("a\tb\nabcdefgh\ti\nabc\tde\tf");
        var window = present(terminal, text);

        assert_screen(terminal, "a       b\nabcdefgh        i\nabc     de      f");
        window.close();
    });

    Test.add_func("/styling/tabs-wrap", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var text = text_of("ab\tcd\tef");
        text.wrap = true;
        var window = present(terminal, text);

        // a tab is a break opportunity, and the spaces it leaves at a break are not drawn
        assert_screen(terminal, "ab      cd\nef");
        window.close();
    });

    Test.add_func("/styling/tabs-input", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window, "a\tb");
        input.cursor = 3;
        settle();

        assert_cmpstr(terminal.get_line(0), CompareOperator.EQ, "a       b");
        int x, y;
        terminal.get_cursor(out x, out y);
        assert_cmpint(x, CompareOperator.EQ, 9);

        input.cursor = 1;
        settle();
        terminal.get_cursor(out x, out y);
        assert_cmpint(x, CompareOperator.EQ, 1);
        window.close();
    });

    Test.add_func("/styling/underline", () => {
        var red = new Glyph.RgbColor(255, 0, 0);
        var curly = new Glyph.Style(null, null, Glyph.Attributes.NONE, Glyph.Underline.CURLY, red);

        // the underline color is converted for the profile like any other color
        assert_cmpstr(
            Glyph.Style.sgr(curly, terminal_with(Glyph.ColorProfile.ANSI256)),
            CompareOperator.EQ,
            "\x1b[0;4:3;39;49;58;5;196m"
        );
        // underlines have no 16 color codes, so the palette index is used
        assert_cmpstr(
            Glyph.Style.sgr(curly, terminal_with(Glyph.ColorProfile.ANSI)),
            CompareOperator.EQ,
            "\x1b[0;4:3;39;49;58;5;9m"
        );
        assert_cmpstr(
            Glyph.Style.sgr(curly, terminal_with(Glyph.ColorProfile.NO_COLOR)),
            CompareOperator.EQ,
            "\x1b[0;4:3;39;49m"
        );
    });

    Test.add_func("/styling/border-over-content", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 1);
        var blue = new Glyph.PaletteColor(4);
        var text = text_of("abc");
        text.halign = Glyph.Align.START;
        text.style = new Glyph.Style(null, blue);
        text.padding = new Glyph.Edges(0, 0, 0, -1);
        text.border = new Glyph.Border.single(null, Glyph.Sides.LEFT);
        var window = present(terminal, text);
        assert_screen(terminal, "│bc");
        assert_true(terminal.get_style(0, 0).bg.equal(blue));
        window.close();
    });

    Test.add_func("/styling/border-pattern", () => {
        var terminal = new Glyph.HeadlessTerminal(7, 5);
        // where the pattern could be taken for a single cluster
        terminal.cluster_graphemes();
        var box = new Glyph.Box();
        box.border =
            (Glyph.Border)Object.new(
                typeof(Glyph.Border),
                top: "-_",
                bottom: "日-",
                left: "|:",
                right: ":|",
                top_left: "+",
                top_right: "+",
                bottom_left: "+",
                bottom_right: "+"
            );
        var window = present(terminal, box);
        // the last 日 does not fit
        assert_screen(terminal, "+-_-_-+\n|     :\n:     |\n|     :\n+日-日+");
        window.close();
    });

    Test.add_func("/styling/border-sides", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 3);
        var text = text_of("hi");
        text.halign = Glyph.Align.START;
        text.valign = Glyph.Align.START;
        var window = present(terminal, text);

        // a side takes up the corners it shares with a missing side
        text.border = new Glyph.Border.single(null, Glyph.Sides.TOP | Glyph.Sides.LEFT);
        settle();
        assert_screen(terminal, "┌──\n│hi\n");

        text.border = new Glyph.Border.single(null, Glyph.Sides.TOP | Glyph.Sides.BOTTOM);
        settle();
        assert_screen(terminal, "──\nhi\n──");

        // fits on a single row
        text.border = new Glyph.Border.single(null, Glyph.Sides.LEFT);
        settle();
        assert_screen(terminal, "│hi\n\n");
        assert_cmpint(text.height, CompareOperator.EQ, 1);
        window.close();
    });

    Test.add_func("/styling/border-sides-click", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 2);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var input = new Glyph.Input("abc");
        input.border = new Glyph.Border.single(null, Glyph.Sides.TOP);
        box.append(input);
        var window = present(terminal, box);

        // without a left side the text starts in the first column
        terminal.send(mouse(0, 1, 1));
        assert_cmpint(input.cursor, CompareOperator.EQ, 1);
        window.close();
    });

    Test.add_func("/styling/links", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        var text = new Glyph.Text();
        var link = new Glyph.Span("docs");
        link.link = "https://example.com/docs";
        text.append_span(new Glyph.Span("see "));
        text.append_span(link);
        text.append_span(new Glyph.Span("!"));
        var window = present(terminal, text);

        assert_null(terminal.get_link(3, 0));
        assert_cmpstr(terminal.get_link(4, 0), CompareOperator.EQ, "https://example.com/docs");
        assert_cmpstr(terminal.get_link(7, 0), CompareOperator.EQ, "https://example.com/docs");
        assert_null(terminal.get_link(8, 0));
        var output = terminal.take_output();
        assert_true(output.contains("\x1b]8;;https://example.com/docs\x1b\\docs\x1b]8;;\x1b\\"));

        // only the link changes, which is enough to rewrite the cells
        link.link = "https://example.com/other";
        settle();
        assert_cmpstr(terminal.get_link(5, 0), CompareOperator.EQ, "https://example.com/other");
        assert_true(terminal.take_output().contains("https://example.com/other"));

        link.link = null;
        settle();
        assert_null(terminal.get_link(5, 0));
        window.close();
    });
}
