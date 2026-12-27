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

    Test.add_func("/styling/underline-drawn", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var text = text_of("hi");
        var blue = new Glyph.RgbColor(0, 0, 255);
        text.style = new Glyph.Style(
            null,
            null,
            Glyph.Attributes.NONE,
            Glyph.Underline.DOTTED,
            blue
        );
        var window = present(terminal, text);

        var style = terminal.get_style(0, 0);
        assert_true(style.underline == Glyph.Underline.DOTTED);
        assert_true(style.underline_color.equal(blue));
        assert_null(terminal.get_style(2, 0));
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
