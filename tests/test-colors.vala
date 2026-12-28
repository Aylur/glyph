Glyph.Terminal terminal_with(Glyph.ColorProfile profile) {
    var terminal = new Glyph.HeadlessTerminal(1, 1);
    terminal.color_profile = profile;
    return terminal;
}

string sgr_of(Glyph.Color color, Glyph.ColorProfile profile, bool background = false) {
    return color.sgr(background ? 48 : 38, terminal_with(profile));
}

void assert_rgb(Glyph.Color? color, uint hex) {
    assert_nonnull(color);
    assert_true(color.equal(new Glyph.RgbColor.hex(hex)));
}

void add_color_tests() {
    Test.add_func("/colors/mix", () => {
        // even steps of lightness, and no gray between opposite colors
        var black = new Glyph.RgbColor.hex(0x000000);
        assert_rgb(black.mix(new Glyph.RgbColor.hex(0xffffff), 0.5), 0x636363);
        var blue = new Glyph.RgbColor.hex(0x0000ff);
        var yellow = new Glyph.RgbColor.hex(0xffff00);
        assert_rgb(blue.mix(yellow, 0.5), 0x6cabc7);

        assert_rgb(blue.mix(yellow, -1), 0x0000ff);
        assert_rgb(blue.mix(yellow, 2), 0xffff00);
    });

    Test.add_func("/colors/gradient", () => {
        var terminal = new Glyph.HeadlessTerminal(7, 5);
        var gradient = new Glyph.GradientColor(
            {
                new Glyph.RgbColor.hex(0x000000),
                new Glyph.RgbColor.hex(0x640000),
                new Glyph.RgbColor.hex(0x640064),
            }
        );
        var text = new Glyph.Text();
        var span = new Glyph.Span();
        span.content = "abcde";
        span.style = new Glyph.Style(gradient);
        text.append_span(span);
        text.border = new Glyph.Border.single(new Glyph.Style(new Glyph.GradientColor(
            { new Glyph.RgbColor.hex(0), new Glyph.RgbColor.hex(0xffffff) },
            270
        )));
        var window = present(terminal, text);

        // over the content box, and the border over all 5 rows
        assert_rgb(terminal.get_style(1, 1).fg, 0x000000);
        assert_rgb(terminal.get_style(2, 1).fg, 0x220000);
        assert_rgb(terminal.get_style(3, 1).fg, 0x640000);
        assert_rgb(terminal.get_style(5, 1).fg, 0x640064);
        assert_rgb(terminal.get_style(0, 1).fg, 0x222222);
        assert_rgb(terminal.get_style(6, 4).fg, 0xffffff);
        window.close();
    });

    Test.add_func("/colors/gradient-scrolled", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 2);
        var line = new Glyph.Separator(Glyph.Orientation.VERTICAL);
        line.height_request = 5;
        line.style = new Glyph.Style(new Glyph.GradientColor(
            { new Glyph.RgbColor.hex(0), new Glyph.RgbColor.hex(0xffffff) },
            270
        ));
        var viewport = new Glyph.Viewport();
        viewport.child = line;
        var window = present(terminal, viewport);
        viewport.scroll_y = 2;
        settle();
        // stays with the widget rather than what is visible of it
        assert_rgb(terminal.get_style(0, 0).fg, 0x636363);
        assert_rgb(terminal.get_style(0, 1).fg, 0xaeaeae);
        window.close();
    });

    Test.add_func("/colors/gradient-angle", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 3);
        var text = new Glyph.Text();
        var span = new Glyph.Span();
        span.content = "aaaaa\nbbbbb\nccccc";
        span.style = new Glyph.Style(new Glyph.GradientColor(
            { new Glyph.RgbColor.hex(0), new Glyph.RgbColor.hex(0xffffff) },
            45
        ));
        text.append_span(span);
        var window = present(terminal, text);
        assert_rgb(terminal.get_style(0, 2).fg, 0x000000);
        assert_rgb(terminal.get_style(4, 0).fg, 0xffffff);
        // 5 by 3 cells are a square of pixels from center to center
        assert_rgb(terminal.get_style(0, 0).fg, 0x636363);
        assert_rgb(terminal.get_style(2, 1).fg, 0x636363);
        assert_rgb(terminal.get_style(4, 2).fg, 0x636363);
        window.close();
    });

    Test.add_func("/colors/gradient-palette", () => {
        var terminal = new Glyph.HeadlessTerminal(3, 1);
        var line = new Glyph.Separator();
        line.grapheme = " ";
        line.style = new Glyph.Style(
            null,
            new Glyph.GradientColor({ new Glyph.PaletteColor(4), new Glyph.PaletteColor(2) })
        );
        var window = present(terminal, line);
        terminal.send("\x1b]4;4;rgb:00/00/64\x1b\\\x1b]4;2;rgb:00/64/00\x1b\\");
        settle();
        // the ends stay theme colors, what is between them follows the reported ones
        assert_true(terminal.get_style(0, 0).bg.equal(new Glyph.PaletteColor(4)));
        assert_rgb(terminal.get_style(1, 0).bg, 0x004049);
        assert_true(terminal.get_style(2, 0).bg.equal(new Glyph.PaletteColor(2)));
        window.close();
    });

    Test.add_func("/colors/downsampling", () => {
        var red = new Glyph.RgbColor(255, 0, 0);
        assert_cmpstr(
            sgr_of(red, Glyph.ColorProfile.TRUE_COLOR),
            CompareOperator.EQ,
            "38;2;255;0;0"
        );
        assert_cmpstr(sgr_of(red, Glyph.ColorProfile.ANSI256), CompareOperator.EQ, "38;5;196");
        assert_cmpstr(sgr_of(red, Glyph.ColorProfile.ANSI), CompareOperator.EQ, "91");
        assert_cmpstr(sgr_of(red, Glyph.ColorProfile.ANSI, true), CompareOperator.EQ, "101");
        assert_cmpstr(sgr_of(red, Glyph.ColorProfile.NO_COLOR), CompareOperator.EQ, "39");

        var gray = new Glyph.RgbColor(128, 128, 128);
        assert_cmpstr(sgr_of(gray, Glyph.ColorProfile.ANSI256), CompareOperator.EQ, "38;5;244");

        var palette = new Glyph.PaletteColor(1);
        assert_cmpstr(sgr_of(palette, Glyph.ColorProfile.ANSI), CompareOperator.EQ, "31");
        assert_cmpstr(sgr_of(palette, Glyph.ColorProfile.ANSI256), CompareOperator.EQ, "38;5;1");
        assert_cmpstr(
            sgr_of(new Glyph.PaletteColor(196), Glyph.ColorProfile.ANSI),
            CompareOperator.EQ,
            "91"
        );
        assert_cmpstr(sgr_of(palette, Glyph.ColorProfile.NO_COLOR, true), CompareOperator.EQ, "49");

        // attributes stay without colors
        var bold_red = new Glyph.Style(red, null, Glyph.Attributes.BOLD);
        assert_cmpstr(
            Glyph.Style.sgr(bold_red, terminal_with(Glyph.ColorProfile.NO_COLOR)),
            CompareOperator.EQ,
            "\x1b[0;1;39;49m"
        );
    });

    Test.add_func("/colors/detection", () => {
        assert_true(
            Glyph.Terminal.detect_color_profile("1", "truecolor", "xterm-256color", null) ==
            Glyph.ColorProfile.NO_COLOR
        );
        assert_true(
            Glyph.Terminal.detect_color_profile("", "truecolor", "xterm", null) ==
            Glyph.ColorProfile.TRUE_COLOR
        );
        assert_true(
            Glyph.Terminal.detect_color_profile(null, null, "xterm-kitty", null) ==
            Glyph.ColorProfile.TRUE_COLOR
        );
        assert_true(
            Glyph.Terminal.detect_color_profile(null, null, "xterm-256color", null) ==
            Glyph.ColorProfile.ANSI256
        );
        assert_true(
            Glyph.Terminal.detect_color_profile(null, null, "xterm-256color", "WezTerm") ==
            Glyph.ColorProfile.TRUE_COLOR
        );
        assert_true(
            Glyph.Terminal.detect_color_profile(null, null, "xterm", "Apple_Terminal") ==
            Glyph.ColorProfile.ANSI256
        );
        assert_true(
            Glyph.Terminal.detect_color_profile(null, null, "xterm", null) ==
            Glyph.ColorProfile.ANSI
        );
        assert_true(
            Glyph.Terminal.detect_color_profile(null, null, "dumb", null) ==
            Glyph.ColorProfile.NO_COLOR
        );
    });

    Test.add_func("/colors/parse", () => {
        var color = Glyph.Terminal.parse_color("rgb:ffff/0000/8080");
        assert_nonnull(color);
        assert_true(color.equal(new Glyph.RgbColor(255, 0, 128)));
        assert_true(Glyph.Terminal.parse_color("rgb:f/0/8").equal(new Glyph.RgbColor(255, 0, 136)));
        assert_null(Glyph.Terminal.parse_color("rgb:ff/00"));
        assert_null(Glyph.Terminal.parse_color("rgba:ff/00/00/ff"));
        assert_null(Glyph.Terminal.parse_color("rgb:zz/00/00"));
    });

    Test.add_func("/colors/profile", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var text = text_of("hi");
        text.style = new Glyph.Style(new Glyph.RgbColor(255, 0, 0));
        var window = present(terminal, text);
        assert_true(terminal.get_style(0, 0).fg is Glyph.RgbColor);

        terminal.color_profile = Glyph.ColorProfile.ANSI;
        settle();
        assert_true(terminal.get_style(0, 0).fg.equal(new Glyph.PaletteColor(9)));

        terminal.color_profile = Glyph.ColorProfile.NO_COLOR;
        settle();
        assert_null(terminal.get_style(0, 0));
        window.close();
    });

    Test.add_func("/colors/background", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var black = new Glyph.RgbColor(0, 0, 0);
        var white = new Glyph.RgbColor(255, 255, 255);
        var window = present(terminal, text_of("hi"));

        terminal.send("\x1b]11;rgb:ffff/ffff/ffff\x1b\\\x1b]10;rgb:0000/0000/0000\x1b\\");
        assert_false(terminal.dark_background);
        assert_true(terminal.background_color.equal(white));
        assert_true(terminal.foreground_color.equal(black));

        terminal.send("\x1b]11;rgb:1e1e/1e1e/2e2e\x1b\\");
        assert_true(terminal.dark_background);
        window.close();
    });

    Test.add_func("/colors/palette", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var text = text_of("hi");
        // a red that is nearer to xterm's red (1) than to its bright red (9)
        text.style = new Glyph.Style(new Glyph.RgbColor(0xd0, 0x10, 0x10));
        terminal.color_profile = Glyph.ColorProfile.ANSI;
        var window = present(terminal, text);

        assert_null(terminal.get_palette_color(1));
        assert_true(terminal.get_style(0, 0).fg.equal(new Glyph.PaletteColor(1)));

        var changes = 0;
        terminal.palette_changed.connect(() => changes++);
        // a theme whose red is dark, and whose bright red matches the color
        terminal.send("\x1b]4;1;rgb:8080/0000/0000\x1b\\\x1b]4;9;rgb:d0d0/1010/1010\x07");
        settle();
        assert_cmpint(changes, CompareOperator.EQ, 2);
        assert_true(terminal.get_palette_color(9).equal(new Glyph.RgbColor(0xd0, 0x10, 0x10)));
        assert_null(terminal.get_palette_color(2));
        assert_null(terminal.get_palette_color(16));
        assert_true(terminal.get_style(0, 0).fg.equal(new Glyph.PaletteColor(9)));
        window.close();
    });
}
