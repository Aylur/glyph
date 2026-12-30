Glyph.Text text_of(string content) {
    var text = new Glyph.Text();
    text.append(new Glyph.Span(content));
    return text;
}

void set_content(Glyph.Text text, string content) {
    text.get_spans()[0].content = content;
}

void settle() {
    while (MainContext.default().iteration(false)) {}
}

Glyph.Window present(Glyph.HeadlessTerminal terminal, Glyph.Widget child) {
    var window = new Glyph.Window.for_terminal(terminal);
    window.child = child;
    try {
        window.present();
    } catch (Glyph.TerminalError error) {
        assert_no_error(error);
    }
    settle();
    return window;
}

void add_headless_tests() {
    Test.add_func("/headless/suspend", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var window = present(terminal, text_of("a"));
        suspend(terminal);
        assert_false(terminal.active);
        assert_false(terminal.alternate_screen);

        try {
            terminal.suspend();
            assert_not_reached();
        } catch (Glyph.TerminalError error) {
            assert_true(error is Glyph.TerminalError.FAILED);
        }

        // the root on screen before keeps its place
        var other = new Glyph.Window.for_terminal(terminal);
        other.child = text_of("b");
        try {
            other.present();
            assert_not_reached();
        } catch (Glyph.TerminalError error) {
            assert_true(error is Glyph.TerminalError.FAILED);
        }

        terminal.resume();
        settle();
        assert_screen(terminal, "a");

        // until it closes
        suspend(terminal);
        window.close();
        present_root(other);
        assert_false(terminal.active);
        terminal.resume();
        settle();
        assert_screen(terminal, "b");

        suspend(terminal);
        other.close();
        terminal.resume();
        assert_false(terminal.active);
    });

    Test.add_func("/headless/box-and-border", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 4);
        var box = new Glyph.Box(VERTICAL);
        box.border = new Glyph.Border.rounded();
        box.append(text_of("one"));
        box.append(text_of("日本"));
        var window = present(terminal, box);

        assert_cmpstr(
            terminal.get_text(),
            EQ,
            string.joinv(
                "\n",
                {
                    "╭──────────╮",
                    "│one       │",
                    "│日本      │",
                    "╰──────────╯",
                }
            )
        );
        window.close();
    });

    Test.add_func("/headless/style", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var text = text_of("hi");
        text.style = new Glyph.Style(new Glyph.RgbColor.hex(0x89b4fa), null, BOLD);
        var window = present(terminal, text);

        var style = terminal.get_style(0, 0);
        assert_nonnull(style);
        assert_true(Glyph.Style.same(style, text.style));
        assert_null(terminal.get_style(3, 0));
        window.close();
    });

    Test.add_func("/headless/redraw-only-changes", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var text = text_of("abc");
        var window = present(terminal, text);
        terminal.take_output();

        set_content(text, "abd");
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "abd");

        var output = terminal.take_output();
        assert_true(output.contains("d"));
        assert_false(output.contains("ab"));

        // the buffers are reused, so the next frames compare against the right one
        set_content(text, "abc");
        settle();
        output = terminal.take_output();
        assert_cmpstr(terminal.get_text(), EQ, "abc");
        assert_true(output.contains("c"));
        assert_false(output.contains("ab"));

        set_content(text, "x");
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "x");
        window.close();
    });

    Test.add_func("/headless/homogeneous", () => {
        var terminal = new Glyph.HeadlessTerminal(13, 1);
        var box = new Glyph.Box(HORIZONTAL, 1);
        box.homogeneous = true;
        box.append(text_of("a"));
        box.append(text_of("bbb"));
        box.append(text_of("c"));
        box.get_children().nth_data(0).hexpand = true;
        var window = present(terminal, box);

        // 11 cells without the gaps, the ones left over go to the first children
        assert_screen(terminal, "a    bbb  c");
        assert_cmpint(box.get_children().last().data.width, EQ, 3);

        // as wide as the widest child for each of them
        box.halign = START;
        settle();
        assert_cmpint(box.width, EQ, 11);
        assert_screen(terminal, "a   bbb c");

        // hidden children get no share
        box.halign = FILL;
        box.get_children().nth_data(0).visible = false;
        settle();
        assert_screen(terminal, "bbb    c");
        window.close();
    });

    Test.add_func("/headless/halign", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 4);
        var box = new Glyph.Box(VERTICAL);
        Glyph.Align[] aligns = {
            FILL,
            START,
            CENTER,
            END,
        };
        foreach (var align in aligns) {
            var text = text_of("ab");
            text.halign = align;
            box.append(text);
        }
        var window = present(terminal, box);

        assert_cmpstr(terminal.get_text(), EQ, "ab\nab\n    ab\n        ab");
        window.close();
    });

    Test.add_func("/headless/valign", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 5);
        var box = new Glyph.Box(HORIZONTAL);
        Glyph.Align[] aligns = { START, CENTER, END };
        foreach (var align in aligns) {
            var text = text_of("x");
            text.valign = align;
            box.append(text);
        }
        var window = present(terminal, box);

        assert_cmpstr(terminal.get_text(), EQ, "x\n\n x\n\n  x");
        window.close();
    });

    Test.add_func("/headless/align-bordered", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 5);
        var inner = new Glyph.Box(VERTICAL);
        inner.border = new Glyph.Border.rounded();
        inner.halign = CENTER;
        inner.valign = CENTER;
        inner.margin = new Glyph.Edges(0, 1, 0, 0);
        inner.append(text_of("hi"));
        var window = present(terminal, inner);

        assert_cmpstr(terminal.get_text(), EQ, "\n  ╭──╮\n  │hi│\n  ╰──╯\n");
        window.close();
    });

    Test.add_func("/headless/text-lines", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 4);
        var box = new Glyph.Box(VERTICAL);
        var text = text_of("one\ntwo three\n日本");
        box.append(text);
        box.append(text_of("after"));
        var window = present(terminal, box);

        assert_cmpstr(terminal.get_text(), EQ, "one\ntwo three\n日本\nafter");
        assert_cmpint(text.width, EQ, 10);
        assert_cmpint(text.height, EQ, 3);
        window.close();
    });

    Test.add_func("/headless/text-justify", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        var text = text_of("a\nbbbbb\ncc");
        var window = present(terminal, text);

        text.justify = CENTER;
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "  a\nbbbbb\n cc");

        text.justify = RIGHT;
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "    a\nbbbbb\n   cc");
        window.close();
    });

    Test.add_func("/headless/text-align", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 4);
        var text = text_of("ab\nc");
        text.halign = END;
        text.valign = END;
        var window = present(terminal, text);
        assert_cmpstr(terminal.get_text(), EQ, "\n\n        ab\n        c");

        text.halign = CENTER;
        text.valign = CENTER;
        text.justify = RIGHT;
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "\n    ab\n     c\n");
        window.close();
    });

    Test.add_func("/headless/text-clipped", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 2);
        var text = text_of("abcdef\nxy");
        text.justify = RIGHT;
        text.halign = END;
        var window = present(terminal, text);

        assert_cmpstr(terminal.get_text(), EQ, "abcd\n  xy");
        window.close();
    });

    Test.add_func("/headless/text-wrap", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 4);
        var text = text_of("the quick brown fox jumps");
        text.wrap = true;
        var window = present(terminal, text);
        assert_cmpstr(terminal.get_text(), EQ, "the quick\nbrown fox\njumps\n");

        set_content(text, "abcdefghijklm x\n  indented");
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "abcdefghij\nklm x\n  indented\n");

        text.wrap = false;
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "abcdefghij\n  indented\n\n");
        window.close();
    });

    Test.add_func("/headless/text-wrap-in-box", () => {
        var terminal = new Glyph.HeadlessTerminal(7, 4);
        var box = new Glyph.Box(VERTICAL);
        var text = text_of("aaa bbb ccc");
        text.wrap = true;
        box.append(text);
        box.append(text_of("after"));
        var window = present(terminal, box);

        assert_cmpstr(terminal.get_text(), EQ, "aaa bbb\nccc\nafter\n");
        window.close();
    });

    Test.add_func("/headless/text-wrap-wide", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 3);
        var text = text_of("日本語です");
        text.wrap = true;
        var window = present(terminal, text);

        assert_cmpstr(terminal.get_text(), EQ, "日本\n語で\nす");
        window.close();
    });

    Test.add_func("/headless/text-justify-fill", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        var text = text_of("aaaa bbbb c d e ffff gg");
        text.wrap = true;
        text.justify = FILL;
        var window = present(terminal, text);

        assert_cmpstr(terminal.get_text(), EQ, "aaaa  bbbb\nc d e ffff\ngg");

        set_content(text, "aaaa bbbb c d ee f");
        text.justify = FILL_LAST_LINE;
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "aaaa  bbbb\nc  d  ee f\n");

        text.wrap = false;
        set_content(text, "a b\nc");
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "a        b\nc\n");

        text.wrap = true;
        set_content(text, "single");
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "single\n\n");
        window.close();
    });

    Test.add_func("/headless/resize", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        var box = new Glyph.Box(HORIZONTAL);
        box.border = new Glyph.Border.single();
        var window = present(terminal, box);

        terminal.resize(6, 2);
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "┌────┐\n└────┘");
        window.close();
    });

    Test.add_func("/headless/detection", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var window = present(terminal, text_of(""));
        assert_true(terminal.detected);

        terminal.send("\x1b[?1u\x1b[?2026;2$y\x1bP>|test(1.0)\x1b\\");
        assert_true(terminal.kitty_keyboard);
        assert_true(terminal.synchronized_output);
        assert_false(terminal.grapheme_clusters);
        assert_cmpstr(terminal.program, EQ, "test(1.0)");
        window.close();
    });

    Test.add_func("/headless/input", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        string[] keys = {};
        string? pasted = null;
        terminal.key_pressed.connect((event) => keys += event.to_string());
        terminal.pasted.connect((text) => pasted = text);
        var window = present(terminal, text_of(""));

        terminal.send("a\x1b\x1b[1;5C\x1b[200~xy\x1b[201~");
        assert_cmpstr(string.joinv(" ", keys), EQ, "a escape ctrl+right");
        assert_cmpstr(pasted, EQ, "xy");
        window.close();
    });

    Test.add_func("/headless/key-release", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        string[] pressed = {};
        string[] released = {};
        terminal.key_pressed.connect((event) => pressed += event.to_string());
        terminal.key_released.connect((event) => released += event.to_string());
        var window = present(terminal, text_of(""));
        assert_true(terminal.take_output().contains("\x1b[>3u"));

        terminal.send("a\x1b[97;1:2u\x1b[97;1:3u\x1b[1;5:3A");
        assert_cmpstr(string.joinv(" ", pressed), EQ, "a a");
        assert_cmpstr(string.joinv(" ", released), EQ, "a ctrl+up");
        window.close();
    });
}
