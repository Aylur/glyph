// 👨‍👩‍👧, three emoji joined by U+200D
const string FAMILY = "👨\u200d👩\u200d👧";

// é as e followed by U+0301, a combining acute accent
const string E_ACUTE = "e\u0301";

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
        var clusters = Glyph.split_graphemes(E_ACUTE + FAMILY + "🇩🇪" + "a");
        assert_cmpint(clusters.length, CompareOperator.EQ, 4);
        assert_cmpstr(clusters[1], CompareOperator.EQ, FAMILY);

        assert_cmpint(Glyph.cluster_width(FAMILY, false), CompareOperator.EQ, 6);
        assert_cmpint(Glyph.cluster_width(FAMILY, true), CompareOperator.EQ, 2);
        assert_cmpint(Glyph.cluster_width(clusters[2], true), CompareOperator.EQ, 2);
        assert_cmpint(Glyph.cluster_width(E_ACUTE, false), CompareOperator.EQ, 1);
    });

    Test.add_func("/text/combining-marks", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var window = present(terminal, text_of(E_ACUTE + "x"));
        assert_screen(terminal, E_ACUTE + "x");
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

    Test.add_func("/text/cluster-repositions-cursor", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 1);
        var text = text_of(FAMILY + "ab");
        var window = present(terminal, text);

        // the cell after the cluster gets its own cursor move, at column 7 in this mode
        assert_true(terminal.take_output().contains("\x1b[1;7H"));
        window.close();
    });

    Test.add_func("/text/grapheme-probe", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 2);
        terminal.cluster_graphemes();
        var text = text_of(FAMILY + "x");
        text.halign = Glyph.Align.START;
        var window = present(terminal, text);

        // without mode 2027 the probe follows the first device attributes reply, and the
        // cursor advancing to column 3 shows the terminal clusters graphemes on its own
        var output = terminal.take_output();
        assert_true(output.contains("\x1b" + "7\r" + FAMILY + "\x1b[6n"));
        assert_false(output.contains("\x1b[?2027h"));
        assert_true(terminal.grapheme_clusters);
        assert_cmpint(text.width, CompareOperator.EQ, 3);
        assert_screen(terminal, FAMILY + "x\n");
        window.close();
    });

    Test.add_func("/text/no-probe-with-2027", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 2);
        var window = new Glyph.Window(terminal);
        window.child = text_of("x");
        try {
            window.present();
        } catch (Glyph.TerminalError error) {
            assert_no_error(error);
        }

        // the terminal reports mode 2027 before answering device attributes
        terminal.send("\x1b[?2027;2$y");
        settle();
        assert_true(terminal.detected);
        assert_true(terminal.grapheme_clusters);
        assert_false(terminal.take_output().contains(FAMILY));
        window.close();
    });

    Test.add_func("/text/cluster-erased-first", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 1);
        var window = present(terminal, text_of(FAMILY));

        // erased in case the terminal draws the cluster narrower than 6 cells
        assert_true(terminal.take_output().contains("\x1b[6X" + FAMILY));
        window.close();
    });

    Test.add_func("/text/line-breaking", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 3);
        var text = wrapping_text("foo-bar baz");
        var window = present(terminal, text);
        assert_screen(terminal, "foo-\nbar\nbaz");

        // no break at the no-break space (U+00A0)
        terminal.resize(4, 3);
        set_content(text, "aa\u00a0bb cc");
        settle();
        assert_screen(terminal, "aa\u00a0b\nb cc\n");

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
        text.append_span(hello);
        text.append_span(world);
        var window = present(terminal, text);

        assert_screen(terminal, "hello\nworld");
        assert_null(terminal.get_style(0, 0));
        assert_true(Glyph.Style.same(terminal.get_style(0, 1), bold));

        world.content = "you";
        settle();
        assert_screen(terminal, "hello\nyou");

        text.remove_span(world);
        settle();
        assert_screen(terminal, "hello\n");

        // a span moves when it is added to another text
        var other = new Glyph.Text();
        other.append_span(hello);
        assert_true(hello.parent == other);
        assert_cmpint(text.get_spans().length, CompareOperator.EQ, 0);
        window.close();
    });

    Test.add_func("/text/span-at", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 4);
        var text = new Glyph.Text();
        text.wrap = true;
        text.border = new Glyph.Border.single();
        text.padding = new Glyph.Edges(0, 0, 0, 1);
        text.justify = Glyph.Justification.RIGHT;
        var a = new Glyph.Span("aa ");
        var b = new Glyph.Span("bbbbbb");
        text.append_span(a);
        text.append_span(b);
        var window = present(terminal, text);

        // content box is 9 wide: "aa bbbbbb", right justified in a block of 9
        assert_screen(terminal, "┌──────────┐\n│ aa bbbbbb│\n│          │\n└──────────┘");
        assert_null(text.get_span_at(0, 1)); // border
        assert_null(text.get_span_at(1, 1)); // padding
        assert_true(text.get_span_at(2, 1) == a);
        assert_true(text.get_span_at(4, 1) == a); // the space belongs to `a`
        assert_true(text.get_span_at(5, 1) == b);
        assert_true(text.get_span_at(10, 1) == b);
        assert_null(text.get_span_at(2, 2)); // below the last line

        terminal.resize(8, 4);
        settle();
        // content box is 5 wide, so `b` breaks inside the word and its last cell is cut off
        assert_screen(terminal, "┌──────┐\n│    aa│\n│ bbbbb│\n└──────┘");
        assert_null(text.get_span_at(2, 1)); // left of the right justified line
        assert_true(text.get_span_at(5, 1) == a);
        assert_true(text.get_span_at(2, 2) == b);

        text.wrap = false;
        text.ellipsize = Glyph.EllipsizeMode.END;
        text.justify = Glyph.Justification.LEFT;
        settle();
        assert_screen(terminal, "┌──────┐\n│ aa b…│\n│      │\n└──────┘");
        assert_true(text.get_span_at(6, 1) == b); // the … stands for `b`
        window.close();
    });

    Test.add_func("/text/control-characters", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        var text = text_of("a\x1b[31mb");
        text.get_spans()[0].link = "https://example.com/\x1b]8;;evil\x07";
        var window = present(terminal, text);

        // control characters are not drawn, so text cannot write escape sequences
        assert_cmpstr(terminal.get_text(), CompareOperator.EQ, "a[31mb");
        var output = terminal.take_output();
        assert_false(output.contains("\x1b[31m"));
        assert_false(output.contains("\x07"));
        assert_true(output.contains("\x1b]8;;https://example.com/]8;;evil\x1b\\"));
        window.close();
    });

    Test.add_func("/text/wrap-indented", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 3);
        var text = text_of("   abc");
        text.wrap = true;
        var window = present(terminal, text);

        // the indentation stays with the first word instead of becoming an empty line
        assert_cmpstr(terminal.get_text(), CompareOperator.EQ, "   a\nbc\n");
        window.close();
    });

    Test.add_func("/text/wide-overwritten", () => {
        // the half of a wide grapheme that stays uncovered becomes a space
        var right = new Glyph.Buffer(4, 1);
        right.set(0, 0, "日", 2, null);
        right.set(1, 0, "a", 1, null);
        assert_cmpstr(right.cells[0].grapheme, CompareOperator.EQ, " ");
        assert_cmpint(right.cells[0].width, CompareOperator.EQ, 1);
        assert_cmpstr(right.cells[1].grapheme, CompareOperator.EQ, "a");

        var left = new Glyph.Buffer(4, 1);
        left.set(0, 0, "日", 2, null);
        left.set(0, 0, "a", 1, null);
        assert_cmpstr(left.cells[0].grapheme, CompareOperator.EQ, "a");
        assert_cmpstr(left.cells[1].grapheme, CompareOperator.EQ, " ");

        // also when a wide grapheme covers half of another one
        var wide = new Glyph.Buffer(4, 1);
        wide.set(1, 0, "日", 2, null);
        wide.set(0, 0, "本", 2, null);
        assert_cmpstr(wide.cells[0].grapheme, CompareOperator.EQ, "本");
        assert_null(wide.cells[1].grapheme);
        assert_cmpstr(wide.cells[2].grapheme, CompareOperator.EQ, " ");
    });

    Test.add_func("/text/slow-grapheme-probe", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 2);
        terminal.cluster_graphemes();
        var window = new Glyph.Window(terminal);
        window.child = text_of("a");
        try {
            window.present();
        } catch (Glyph.TerminalError error) {
            assert_no_error(error);
        }

        // each reply is in time by itself, but not both together
        Thread.usleep(700000);
        while (!terminal.take_output().contains("\x1b[6n")) MainContext.default().iteration(false);
        assert_false(terminal.detected);
        Thread.usleep(400000);
        settle();
        assert_true(terminal.grapheme_clusters);
        window.close();
    });
}
