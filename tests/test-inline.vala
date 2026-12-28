Glyph.Inline present_inline(Glyph.HeadlessTerminal terminal, Glyph.Widget child) {
    var root = new Glyph.Inline.for_terminal(terminal);
    root.child = child;
    try {
        root.present();
    } catch (Glyph.TerminalError error) {
        assert_no_error(error);
    }
    settle();
    return root;
}

Glyph.Box column(string[] lines) {
    var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
    foreach (var line in lines) box.append(text_of(line));
    return box;
}

void add_inline_tests() {
    Test.add_func("/inline/below-prompt", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 5);
        terminal.write("$ run\r\n");
        var root = present_inline(terminal, column({ "one", "two" }));

        assert_false(terminal.alternate_screen);
        assert_screen(terminal, "$ run\none\ntwo\n\n");
        assert_cmpint(root.height, CompareOperator.EQ, 2);
        root.close();
    });

    Test.add_func("/inline/resizes-to-content", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 5);
        terminal.write("$ run\r\n");
        var box = column({ "one" });
        var root = present_inline(terminal, box);

        box.append(text_of("two"));
        box.append(text_of("three"));
        settle();
        assert_screen(terminal, "$ run\none\ntwo\nthree\n");

        box.remove_child(box.get_children().last().data);
        box.remove_child(box.get_children().last().data);
        settle();
        assert_screen(terminal, "$ run\none\n\n\n");

        // never taller than the terminal
        for (int i = 0; i < 8; i++)
            box.append(text_of(i.to_string()));
        settle();
        assert_cmpint(root.height, CompareOperator.EQ, 5);
        root.close();
    });

    Test.add_func("/inline/scrolls-into-view", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 4);
        terminal.write("a\r\nb\r\nc\r\n$ run\r\n");
        var root = present_inline(terminal, column({ "one", "two" }));

        // the frame did not fit below the prompt, so the screen scrolled up
        assert_screen(terminal, "c\n$ run\none\ntwo");
        assert_cmpstr(string.joinv(",", terminal.get_scrollback()), CompareOperator.EQ, "a,b");
        root.close();
    });

    Test.add_func("/inline/static-scrollback", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 4);
        terminal.write("$ run\r\n");
        var root = present_inline(terminal, column({ "frame" }));
        root.static = new Glyph.Static();

        root.static.append(text_of("log 1"));
        root.static.append(column({ "log 2", "log 3" }));
        settle();
        assert_screen(terminal, "log 1\nlog 2\nlog 3\nframe");
        assert_cmpstr(string.joinv(",", terminal.get_scrollback()), CompareOperator.EQ, "$ run");

        root.static.append(text_of("log 4"));
        settle();
        assert_screen(terminal, "log 2\nlog 3\nlog 4\nframe");
        assert_cmpstr(
            string.joinv(",", terminal.get_scrollback()),
            CompareOperator.EQ,
            "$ run,log 1"
        );
        root.close();
    });

    Test.add_func("/inline/close", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 5);
        terminal.write("$ run\r\n");
        var root = present_inline(terminal, column({ "one", "two" }));
        root.close();

        // the last frame stays and the cursor is on the line below it
        assert_false(terminal.active);
        assert_screen(terminal, "$ run\none\ntwo\n\n");
        int x, y;
        assert_true(terminal.get_cursor(out x, out y));
        assert_cmpint(x, CompareOperator.EQ, 0);
        assert_cmpint(y, CompareOperator.EQ, 3);
    });

    Test.add_func("/inline/close-draws-pending", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 5);
        var text = text_of("before");
        var root = present_inline(terminal, text);

        root.static = new Glyph.Static();
        set_content(text, "after");
        root.static.append(text_of("last"));
        root.close();
        assert_screen(terminal, "last\nafter\n\n\n");
    });

    Test.add_func("/inline/one-root-at-a-time", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        var root = present_inline(terminal, text_of("inline"));

        var window = new Glyph.Window.for_terminal(terminal);
        try {
            window.present();
            assert_not_reached();
        } catch (Glyph.TerminalError error) {
            assert_true(error is Glyph.TerminalError.FAILED);
        }
        root.close();

        try {
            window.present();
        } catch (Glyph.TerminalError error) {
            assert_no_error(error);
        }
        settle();
        assert_true(terminal.alternate_screen);
        assert_screen(terminal, "\n\n");
        window.close();

        // the normal screen comes back with the inline frame on it
        assert_false(terminal.alternate_screen);
        assert_screen(terminal, "inline\n\n");
    });

    Test.add_func("/inline/probe-on-first-row", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        var root = new Glyph.Inline.for_terminal(terminal);
        root.child = text_of("x");
        var keys = new Log();
        var controller = new Glyph.KeyController();
        controller.key_pressed.connect((event) => {
            keys.add(event.to_string());
            return true;
        });
        root.add_controller(controller);
        try {
            root.present();
        } catch (Glyph.TerminalError error) {
            assert_no_error(error);
        }
        settle();

        // the probe's cursor position report on the first row reads like Alt+F3 otherwise
        assert_true(terminal.detected);
        assert_cmpstr(string.joinv(", ", keys.entries), CompareOperator.EQ, "");
        assert_screen(terminal, "x\n\n");

        terminal.send("\x1b[1;3R");
        settle();
        assert_cmpstr(string.joinv(", ", keys.entries), CompareOperator.EQ, "alt+f3");
        root.close();
    });

    Test.add_func("/inline/static", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 6);
        terminal.write("$ run\r\n");
        var root = present_inline(terminal, text_of("frame"));
        var written = new Glyph.Static();
        root.static = written;

        var one = text_of("one");
        written.append(one);
        written.append(column({ "two", "three" }));
        settle();
        assert_screen(terminal, "$ run\none\ntwo\nthree\nframe\n");

        // removing a written child, or adding it again, writes nothing
        written.remove(one);
        settle();
        written.append(one);
        settle();
        assert_screen(terminal, "$ run\none\ntwo\nthree\nframe\n");

        // nor does changing it after it was written
        set_content(one, "changed");
        settle();
        assert_screen(terminal, "$ run\none\ntwo\nthree\nframe\n");
        root.close();
    });

    Test.add_func("/inline/static-styled", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 4);
        var root = present_inline(terminal, text_of("frame"));
        root.static = new Glyph.Static();

        var text = text_of("a b");
        var bold = new Glyph.Style(null, null, Glyph.Attributes.BOLD);
        text.style = bold;
        var box = new Glyph.Box();
        box.border = new Glyph.Border.ascii();
        box.halign = Glyph.Align.START;
        box.append(text);
        root.static.append(box);
        settle();

        assert_screen(terminal, "+---+\n|a b|\n+---+\nframe");
        assert_true(Glyph.Style.same(terminal.get_style(1, 1), bold));
        // written lines are as long as their content
        assert_false(terminal.take_output().contains("+---+ "));
        root.close();
    });

    Test.add_func("/inline/static-removed-before-frame", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 4);
        var root = present_inline(terminal, text_of("frame"));
        root.static = new Glyph.Static();

        // removed before it was written, it is still written once
        var gone = text_of("gone");
        root.static.append(gone);
        root.static.remove(gone);
        settle();
        assert_screen(terminal, "gone\nframe\n\n");
        root.close();
    });

    Test.add_func("/inline/static-set-later", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 4);
        var root = present_inline(terminal, text_of("frame"));

        // added before the static is set on the root, written once it is
        var written = new Glyph.Static();
        written.append(text_of("early"));
        root.static = written;
        settle();
        assert_screen(terminal, "early\nframe\n\n");
        root.close();
    });

    Test.add_func("/inline/static-removed-without-root", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 4);
        var root = present_inline(terminal, text_of("frame"));

        // removed while the static was not on a root, it was never written
        var written = new Glyph.Static();
        var again = text_of("again");
        written.append(again);
        written.remove(again);
        root.static = written;
        settle();
        assert_screen(terminal, "frame\n\n\n");

        written.append(again);
        settle();
        assert_screen(terminal, "again\nframe\n\n");
        root.close();
    });

    Test.add_func("/inline/static-moves", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 4);
        var first = new Glyph.Inline.for_terminal(new Glyph.HeadlessTerminal(12, 4));
        var second = present_inline(terminal, text_of("frame"));

        // set on another root, the one it was on lets go of it
        var moved = new Glyph.Static();
        first.static = moved;
        second.static = moved;
        assert_null(first.static);
        assert_true(moved.parent == second);

        first.static = null;
        assert_true(moved.parent == second);
        moved.append(text_of("line"));
        settle();
        assert_screen(terminal, "line\nframe\n\n");

        // as it does when the static becomes an ordinary child
        var box = new Glyph.Box();
        box.append(moved);
        assert_null(second.static);
        assert_true(moved.parent == box);
        second.close();
    });
}
