const string FAMILY = "\xf0\x9f\x91\xa8\xe2\x80\x8d\xf0\x9f\x91\xa9\xe2\x80\x8d\xf0\x9f\x91\xa7";

Glyph.Text wrapping_text(string content) {
    var text = text_of(content);
    text.wrap = true;
    return text;
}

void assert_screen(Glyph.HeadlessTerminal terminal, string expected) {
    assert_cmpstr(terminal.get_text(), CompareOperator.EQ, expected);
}

void add_text_tests() {
    Test.add_func("/text/graphemes", () => {
        var clusters = Glyph.split_graphemes(
            "e\xcc\x81" + FAMILY + "\xf0\x9f\x87\xa9\xf0\x9f\x87\xaa" + "a"
        );
        assert_cmpint(clusters.length, CompareOperator.EQ, 4);
        assert_cmpstr(clusters[1], CompareOperator.EQ, FAMILY);

        assert_cmpint(Glyph.cluster_width(FAMILY, false), CompareOperator.EQ, 6);
        assert_cmpint(Glyph.cluster_width(FAMILY, true), CompareOperator.EQ, 2);
        assert_cmpint(Glyph.cluster_width(clusters[2], true), CompareOperator.EQ, 2);
        assert_cmpint(Glyph.cluster_width("e\xcc\x81", false), CompareOperator.EQ, 1);
    });

    Test.add_func("/text/combining-marks", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var window = present(terminal, text_of("e\xcc\x81x"));
        assert_screen(terminal, "e\xcc\x81x");
        window.close();
    });

    Test.add_func("/text/grapheme-mode", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var text = text_of(FAMILY + "x");
        text.halign = Glyph.Align.START;
        var window = present(terminal, text);

        assert_false(terminal.grapheme_clusters);
        assert_cmpint(terminal.display_width(FAMILY), CompareOperator.EQ, 6);
        assert_cmpint(text.width, CompareOperator.EQ, 7);
        terminal.take_output();

        // the terminal reports mode 2027 as supported but off
        terminal.send("\x1b[?2027;2$y");
        settle();
        assert_true(terminal.grapheme_clusters);
        assert_true(terminal.take_output().contains("\x1b[?2027h"));
        assert_cmpint(terminal.display_width(FAMILY), CompareOperator.EQ, 2);
        assert_cmpint(text.width, CompareOperator.EQ, 3);
        assert_screen(terminal, FAMILY + "x");

        window.close();
        assert_true(terminal.take_output().contains("\x1b[?2027l"));
    });

    Test.add_func("/text/line-breaking", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 3);
        var text = wrapping_text("foo-bar baz");
        var window = present(terminal, text);
        assert_screen(terminal, "foo-\nbar\nbaz");

        // no break at a no-break space
        terminal.resize(4, 3);
        set_content(text, "aa\xc2\xa0" + "bb cc");
        settle();
        assert_screen(terminal, "aa\xc2\xa0" + "b\nb cc\n");

        set_content(text, "a\r\nb");
        settle();
        assert_screen(terminal, "a\nb\n");
        window.close();
    });

    Test.add_func("/text/ellipsize", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 1);
        var text = text_of("abcdefghij");
        var window = present(terminal, text);

        text.ellipsize = Glyph.EllipsizeMode.END;
        settle();
        assert_screen(terminal, "abcde…");

        text.ellipsize = Glyph.EllipsizeMode.START;
        settle();
        assert_screen(terminal, "…fghij");

        text.ellipsize = Glyph.EllipsizeMode.MIDDLE;
        settle();
        assert_screen(terminal, "abc…ij");

        set_content(text, "abc");
        settle();
        assert_screen(terminal, "abc");
        window.close();
    });

    Test.add_func("/text/lines", () => {
        var terminal = new Glyph.HeadlessTerminal(7, 3);
        var text = wrapping_text("one two three four");
        text.lines = 2;
        var window = present(terminal, text);
        assert_screen(terminal, "one two\nthree\n");

        text.ellipsize = Glyph.EllipsizeMode.END;
        settle();
        assert_screen(terminal, "one two\nthree…\n");
        window.close();
    });

    Test.add_func("/text/max-width-chars", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 3);
        var text = wrapping_text("the quick brown fox jumps");
        text.max_width_chars = 10;
        text.halign = Glyph.Align.START;
        var window = present(terminal, text);

        assert_cmpint(text.width, CompareOperator.EQ, 10);
        assert_screen(terminal, "the quick\nbrown fox\njumps");
        window.close();
    });

    Test.add_func("/text/spans", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 2);
        var bold = new Glyph.Style(null, null, Glyph.Attributes.BOLD);
        var text = new Glyph.Text();
        text.wrap = true;
        var hello = new Glyph.Span("hello ");
        var world = new Glyph.Span("world wide", bold);
        text.append(hello);
        text.append(world);
        var window = present(terminal, text);

        assert_screen(terminal, "hello\nworld");
        assert_null(terminal.get_style(0, 0));
        assert_true(terminal.get_style(0, 1).equal(bold));
        assert_true(text.get_first_child() == hello);
        assert_true(text.get_last_child() == world);
        assert_true(world.parent == text);

        world.content = "you";
        settle();
        assert_screen(terminal, "hello\nyou");

        text.remove(world);
        settle();
        assert_screen(terminal, "hello\n");
        assert_null(world.parent);
        window.close();
    });

    Test.add_func("/text/only-spans", () => {
        if (Test.subprocess()) {
            new Glyph.Text().insert_child(null, new Glyph.Box());
            return;
        }
        Test.trap_subprocess(null, 0, TestSubprocessFlags.DEFAULT);
        Test.trap_assert_failed();
        Test.trap_assert_stderr("*only takes Span children*");
    });
}
