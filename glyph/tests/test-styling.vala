void add_styling_tests() {
    Test.add_func("/styling/draw", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 1);
        var blue = new Glyph.PaletteColor(4);
        var text = text_of("abc");
        text.draw.connect((canvas) => {
            canvas.fill(0, 0, canvas.width, canvas.height, ".", new Glyph.Style(null, blue));
        });
        text.draw.connect_after((canvas) => canvas.set_cell(1, 0, "X"));
        var window = present(terminal, text);

        assert_screen(terminal, "aXc.");
        for (int x = 0; x < 4; x++) assert_true(terminal.get_style(x, 0).bg.equal(blue));
        window.close();
    });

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

        assert_cmpstr(terminal.get_line(0), EQ, "a       b");
        int x, y;
        terminal.get_cursor(out x, out y);
        assert_cmpint(x, EQ, 9);

        input.cursor = 1;
        settle();
        terminal.get_cursor(out x, out y);
        assert_cmpint(x, EQ, 1);
        window.close();
    });

    Test.add_func("/styling/underline", () => {
        var red = new Glyph.RgbColor(255, 0, 0);
        var curly = new Glyph.Style(null, null, NONE, CURLY, red);

        // the underline color is converted for the profile like any other color
        assert_cmpstr(
            Glyph.Style.sgr(curly, terminal_with(ANSI256)),
            EQ,
            "\x1b[0;4:3;39;49;58;5;196m"
        );
        // underlines have no 16 color codes, so the palette index is used
        assert_cmpstr(Glyph.Style.sgr(curly, terminal_with(ANSI)), EQ, "\x1b[0;4:3;39;49;58;5;9m");
        assert_cmpstr(Glyph.Style.sgr(curly, terminal_with(NO_COLOR)), EQ, "\x1b[0;4:3;39;49m");
    });

    Test.add_func("/styling/parse", () => {
        string[,] cases = {
            { "", "" },
            {
                "bg:#1e1e2e fg:blue  underline:curly\n\tbold",
                "bold underline:curly fg:blue bg:#1e1e2e",
            },
            {
                "strikethrough reverse blink italic dim underline",
                "dim italic blink reverse strikethrough underline",
            },
            { "underline-color:#F80 fg:15 bg:16", "underline-color:#ff8800 fg:bright-white bg:16" },
            { "underline fg:red fg:0 underline:none", "fg:black" },
            { "bg:gradient( -22.5,blue , #fff) dim", "dim bg:gradient(-22.5, blue, #ffffff)" },
            {
                "fg:gradient(0, gradient(90, red, 200), 255)",
                "fg:gradient(0, gradient(90, red, 200), 255)",
            },
            { "fg:mix(blue, bg, 0.3) bg:fg", "fg:mix(blue, bg, 0.3) bg:fg" },
            { "fg:mix( blue,#fff , .3) dim", "dim fg:mix(blue, #ffffff, 0.3)" },
            {
                "bg:mix(gradient(0, red, blue), mix(1, 2, 1), 0)",
                "bg:mix(gradient(0, red, blue), mix(red, green, 1), 0)",
            },
        };
        for (int i = 0; i < cases.length[0]; i++) {
            try {
                var style = Glyph.Style.parse(cases[i, 0]);
                assert_cmpstr(style.to_string(), EQ, cases[i, 1]);
                assert_true(Glyph.Style.same(Glyph.Style.parse(cases[i, 1]), style));
            } catch (Error error) {
                Test.message("%s: %s", cases[i, 0], error.message);
                Test.fail();
            }
        }
    });

    Test.add_func("/styling/parse-errors", () => {
        string[] cases = {
            "bolt",
            "none",
            "Bold",
            "color:red",
            "underline:wavy",
            "underline:Curly",
            "fg:",
            "fg: red",
            "fg:purple",
            "fg:Bright_Red",
            "fg:256",
            "fg:-1",
            "fg:#12345",
            "fg:#12345g",
            "fg:gradient(red, blue)",
            "fg:gradient(nan, blue)",
            "fg:gradient(45, blue,)",
            "fg:gradient(45, blue",
            "fg:gradient(45, blue))",
            "fg:gradient()",
            "fg:mix()",
            "fg:mix(red, blue)",
            "fg:mix(red, blue,)",
            "fg:mix(red, blue, green, 0.5)",
            "fg:mix(red, 0.5, blue)",
            "fg:mix(red, blue, 50)",
            "fg:mix(red, blue, -0.1)",
            "fg:mix(red, blue, nan)",
        };
        foreach (var text in cases) {
            try {
                Glyph.Style.parse(text);
                Test.message("\"%s\" is accepted", text);
                Test.fail();
            } catch (Glyph.StyleError error) {
                assert_true(error is Glyph.StyleError.PARSE);
            }
        }
    });

    Test.add_func("/styling/border-over-content", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 1);
        var blue = new Glyph.PaletteColor(4);
        var text = text_of("abc");
        text.halign = START;
        text.style = new Glyph.Style(null, blue);
        text.padding = new Glyph.Edges(0, 0, 0, -1);
        text.border = new Glyph.Border.single(null, LEFT);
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
        text.halign = START;
        text.valign = START;
        var window = present(terminal, text);

        // a side takes up the corners it shares with a missing side
        text.border = new Glyph.Border.single(null, TOP | LEFT);
        settle();
        assert_screen(terminal, "┌──\n│hi\n");

        text.border = new Glyph.Border.single(null, TOP | BOTTOM);
        settle();
        assert_screen(terminal, "──\nhi\n──");

        // fits on a single row
        text.border = new Glyph.Border.single(null, LEFT);
        settle();
        assert_screen(terminal, "│hi\n\n");
        assert_cmpint(text.height, EQ, 1);
        window.close();
    });

    Test.add_func("/styling/border-sides-click", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 2);
        var box = new Glyph.Box(VERTICAL);
        var input = new Glyph.Input("abc");
        input.border = new Glyph.Border.single(null, TOP);
        box.append(input);
        var window = present(terminal, box);

        // without a left side the text starts in the first column
        terminal.send(mouse(0, 1, 1));
        assert_cmpint(input.cursor, EQ, 1);
        window.close();
    });

    Test.add_func("/styling/links", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        var text = new Glyph.Text();
        var link = new Glyph.Span("docs");
        link.link = "https://example.com/docs";
        text.append(new Glyph.Span("see "));
        text.append(link);
        text.append(new Glyph.Span("!"));
        var window = present(terminal, text);

        assert_null(terminal.get_link(3, 0));
        assert_cmpstr(terminal.get_link(4, 0), EQ, "https://example.com/docs");
        assert_cmpstr(terminal.get_link(7, 0), EQ, "https://example.com/docs");
        assert_null(terminal.get_link(8, 0));
        var output = terminal.take_output();
        assert_true(output.contains("\x1b]8;;https://example.com/docs\x1b\\docs\x1b]8;;\x1b\\"));

        // only the link changes, which is enough to rewrite the cells
        link.link = "https://example.com/other";
        settle();
        assert_cmpstr(terminal.get_link(5, 0), EQ, "https://example.com/other");
        assert_true(terminal.take_output().contains("https://example.com/other"));

        link.link = null;
        settle();
        assert_null(terminal.get_link(5, 0));
        window.close();
    });
}
