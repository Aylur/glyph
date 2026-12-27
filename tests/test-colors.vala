Glyph.Terminal terminal_with(Glyph.ColorProfile profile) {
    var terminal = new Glyph.HeadlessTerminal(1, 1);
    terminal.color_profile = profile;
    return terminal;
}

string sgr_of(Glyph.Color color, Glyph.ColorProfile profile, bool background = false) {
    return color.sgr(background, terminal_with(profile));
}

void add_color_tests() {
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

    Test.add_func("/colors/adaptive", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var black = new Glyph.RgbColor(0, 0, 0);
        var white = new Glyph.RgbColor(255, 255, 255);
        var text = text_of("hi");
        text.style = new Glyph.Style(new Glyph.AdaptiveColor(black, white));
        var window = present(terminal, text);

        // dark until the terminal says otherwise
        assert_true(terminal.dark_background);
        assert_true(terminal.get_style(0, 0).fg.equal(white));

        terminal.send("\x1b]11;rgb:ffff/ffff/ffff\x1b\\\x1b]10;rgb:0000/0000/0000\x1b\\");
        settle();
        assert_false(terminal.dark_background);
        assert_true(terminal.background_color.equal(white));
        assert_true(terminal.foreground_color.equal(black));
        assert_true(terminal.get_style(0, 0).fg.equal(black));

        terminal.send("\x1b]11;rgb:1e1e/1e1e/2e2e\x1b\\");
        settle();
        assert_true(terminal.dark_background);

        assert_true(
            new Glyph.AdaptiveColor(black, white).equal(new Glyph.AdaptiveColor(black, white))
        );
        assert_false(
            new Glyph.AdaptiveColor(black, white).equal(new Glyph.AdaptiveColor(white, black))
        );
        window.close();
    });

    Test.add_func("/colors/queries", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var window = present(terminal, text_of("hi"));
        var output = terminal.take_output();
        assert_true(output.contains("\x1b]10;?\x1b\\\x1b]11;?\x1b\\"));
        assert_true(output.contains("\x1b]4;0;?\x1b\\"));
        assert_true(output.contains("\x1b]4;15;?\x1b\\"));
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
