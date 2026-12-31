// an input focused in a window `columns` wide
Glyph.Input focused_input(
    Glyph.HeadlessTerminal terminal,
    out Glyph.Window window,
    string text = ""
) {
    var input = new Glyph.Input(text);
    window = present(terminal, input);
    assert_true(input.grab_focus());
    settle();
    return input;
}

Glyph.TextView focused_view(
    Glyph.HeadlessTerminal terminal,
    out Glyph.Window window,
    string text,
    bool wrap = false
) {
    var view = new Glyph.TextView(text);
    view.wrap = wrap;
    window = present(terminal, view);
    assert_true(view.grab_focus());
    settle();
    return view;
}

void assert_cursor(Glyph.HeadlessTerminal terminal, int expected_x, int expected_y) {
    settle();
    int x, y;
    assert_true(terminal.get_cursor(out x, out y));
    assert_cmpint(x, EQ, expected_x);
    assert_cmpint(y, EQ, expected_y);
}

// which cells of a row are drawn reversed, as `#`
string selected_cells(Glyph.HeadlessTerminal terminal, int y) {
    settle();
    var sb = new StringBuilder();
    for (int x = 0; x < terminal.columns; x++) {
        var attributes = terminal.get_style(x, y)?.attributes ?? Glyph.Attributes.NONE;
        sb.append_c(REVERSE in attributes ? '#' : '.');
    }
    return sb.str;
}

string clipboard_sequence(string text) {
    return "\x1b]52;c;" + Base64.encode(text.data) + "\x1b\\";
}

void add_editing_tests() {
    Test.add_func("/editing/select-keys", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window, "one two");

        terminal.send("\x1b[1;2C\x1b[1;6C");
        assert_cmpstr(selected_cells(terminal, 0), EQ, "###.........");
        // moving without shift goes to the side of the selection it moves to
        terminal.send("\x1b[D");
        assert_cmpint(input.cursor, EQ, 0);
        assert_cmpint(input.selection_bound, EQ, 0);
        terminal.send("\x1b[1;6C\x1b[C");
        assert_cmpint(input.cursor, EQ, 3);

        terminal.send("\x1b[1;2FX");
        assert_cmpstr(input.text, EQ, "oneX");
        terminal.send("\x1b[1;2H\x7f");
        assert_cmpstr(input.text, EQ, "");
        window.close();
    });

    Test.add_func("/editing/select-lines", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 3);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "abc\n\ndef");
        view.cursor = 1;

        terminal.send("\x1b[1;2B\x1b[1;2B");
        assert_cmpstr(selected_cells(terminal, 0), EQ, ".###.");
        assert_cmpstr(selected_cells(terminal, 1), EQ, "#....");
        assert_cmpstr(selected_cells(terminal, 2), EQ, "#....");
        // on the last row it reaches to the end
        terminal.send("\x1b[1;2B");
        assert_cmpstr(selected_cells(terminal, 2), EQ, "###..");

        terminal.send("\r");
        assert_cmpstr(view.text, EQ, "a\n");
        window.close();
    });

    Test.add_func("/editing/select-mouse", () => {
        var terminal = new Glyph.HeadlessTerminal(13, 2);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "one two four\nend");

        terminal.send(mouse(0, 1, 0) + mouse(32, 1, 1) + mouse(0, 1, 1, true));
        assert_cmpint(view.selection_bound, EQ, 1);
        assert_cmpint(view.cursor, EQ, 14);
        // moving after the release does not select
        terminal.send(mouse(35, 3, 0));
        assert_cmpint(view.cursor, EQ, 14);

        // a double click selects a word, also while dragging back over the ones before it
        var click = mouse(0, 5, 0) + mouse(0, 5, 0, true);
        terminal.send(click + mouse(0, 5, 0));
        assert_cmpstr(selected_cells(terminal, 0), EQ, "....###......");
        terminal.send(mouse(32, 1, 0));
        assert_cmpstr(selected_cells(terminal, 0), EQ, "#######......");
        terminal.send(mouse(32, 9, 0) + mouse(0, 9, 0, true));
        assert_cmpstr(selected_cells(terminal, 0), EQ, "....########.");

        // and one more the line
        terminal.send(click);
        assert_cmpint(view.selection_bound, EQ, 0);
        assert_cmpint(view.cursor, EQ, 12);
        window.close();
    });

    Test.add_func("/editing/copy", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "aé\nb\ncd");
        string[] unhandled = {};
        var keys = new Glyph.KeyController();
        keys.key_pressed.connect((event) => {
            unhandled += event.to_string();
            return true;
        });
        window.add_controller(keys);

        terminal.take_output();
        terminal.send("\x03\x18");
        assert_cmpstr(string.joinv(" ", unhandled), EQ, "ctrl+c ctrl+x");
        assert_false(terminal.take_output().contains("\x1b]52"));

        view.cursor = 6;
        view.selection_bound = 1;
        terminal.send("\x03");
        assert_true(terminal.take_output().contains(clipboard_sequence("é\nb\nc")));
        assert_cmpint(view.selection_bound, EQ, 1);
        terminal.send("\x18");
        assert_true(terminal.take_output().contains(clipboard_sequence("é\nb\nc")));
        assert_cmpstr(view.text, EQ, "ad");
        assert_cmpint(unhandled.length, EQ, 2);
        window.close();
    });

    Test.add_func("/editing/undo", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 3);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "");

        // typing is undone by word
        terminal.send("one two\rx");
        terminal.send("\x1a");
        assert_cmpstr(view.text, EQ, "one two\n");
        terminal.send("\x1a\x1a");
        assert_cmpstr(view.text, EQ, "one ");
        terminal.send("\x19");
        assert_cmpstr(view.text, EQ, "one two");
        assert_cmpint(view.cursor, EQ, 7);
        terminal.send("\x1b[122;6u");
        assert_cmpstr(view.text, EQ, "one two\n");

        // a new edit leaves nothing to redo
        terminal.send("\x1a!\x19");
        assert_cmpstr(view.text, EQ, "one two!");

        // deleting in a row is one step, which moving the cursor ends
        terminal.send("\x7f\x7f\x7f\x1b[D\x7f");
        assert_cmpstr(view.text, EQ, "onet");
        terminal.send("\x1a");
        assert_cmpstr(view.text, EQ, "one t");
        terminal.send("\x1a");
        assert_cmpstr(view.text, EQ, "one two!");
        assert_cmpint(view.cursor, EQ, 8);
        window.close();
    });

    Test.add_func("/editing/type-after-set-text", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window);

        terminal.send("a");
        settle();
        input.text = "";
        terminal.send("b");
        settle();
        assert_cmpstr(input.text, EQ, "b");
        // what was typed before is not part of the history anymore
        terminal.send("\x1a\x1a");
        settle();
        assert_cmpstr(input.text, EQ, "");
        window.close();
    });

    Test.add_func("/editing/undo-selection", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 3);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "e1\n日2\n3");
        view.cursor = 1;
        view.selection_bound = 4;

        // the accent joins the letter before it, so the number of clusters changes
        terminal.send("\x1b[200~\u0301\na\x1b[201~");
        assert_cmpstr(view.text, EQ, "e\u0301\na2\n3");
        terminal.send("\x1a");
        assert_cmpstr(view.text, EQ, "e1\n日2\n3");
        assert_cmpint(view.cursor, EQ, 1);
        assert_cmpint(view.selection_bound, EQ, 4);
        terminal.send("\x19");
        assert_cmpstr(view.text, EQ, "e\u0301\na2\n3");

        // steps from before the text is replaced would not fit it
        view.text = "new";
        terminal.send("\x1a");
        assert_cmpstr(view.text, EQ, "new");
        window.close();
    });

    Test.add_func("/editing/lines", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 4);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "");

        terminal.send("first\rx\rthird");
        assert_cmpstr(view.text, EQ, "first\nx\nthird");
        assert_cursor(terminal, 5, 2);
        assert_screen(terminal, "first\nx\nthird\n");

        // the column comes back after a shorter line, until the cursor moves in another way
        terminal.send("\x1b[A");
        assert_cursor(terminal, 1, 1);
        terminal.send("\x1b[A");
        assert_cursor(terminal, 5, 0);
        terminal.send("\x1b[B\x1b[D\x1b[B");
        assert_cursor(terminal, 0, 2);

        // deleting a line break joins the lines
        terminal.send("\x7f");
        assert_cmpstr(view.text, EQ, "first\nxthird");
        terminal.send("\x15\x15");
        assert_cmpstr(view.text, EQ, "firstthird");
        assert_cmpint(view.cursor, EQ, 5);
        terminal.send("\x1b[200~\r\na\tb\rc\x1b[201~\x0b");
        assert_cmpstr(view.text, EQ, "first\na\tb\nc");
        terminal.send("\x1b[A\x05\x0b");
        assert_cmpstr(view.text, EQ, "first\na\tbc");
        window.close();
    });

    Test.add_func("/editing/joined-clusters", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "");
        // an accent typed on its own belongs to the letter before it
        terminal.send("xe\u0301");
        assert_cmpint(view.cursor, EQ, 2);
        terminal.send("\x7f");
        assert_cmpstr(view.text, EQ, "x");
        window.close();
    });

    Test.add_func("/editing/wrap", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 5);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "one two  three\nabcdefgh", true);
        assert_screen(terminal, "one\ntwo\nthree\nabcdef\ngh");

        // up and down go by rows, and so do Home and End
        view.cursor = 1;
        terminal.send("\x1b[B");
        assert_cursor(terminal, 1, 1);
        terminal.send("\x1b[H");
        assert_cmpint(view.cursor, EQ, 4);
        terminal.send("\x1b[F");
        assert_cmpint(view.cursor, EQ, 8);
        terminal.send("\x1b[B\x1b[B\x1b[F");
        assert_cursor(terminal, 5, 3);
        terminal.send("\x1b[C");
        assert_cursor(terminal, 0, 4);

        // the cursor goes to a new row after a full one
        view.text = "abcdef";
        view.cursor = 6;
        assert_cursor(terminal, 0, 1);

        // spaces hang over the end of a row
        view.text = "abcd    e";
        view.cursor = 7;
        assert_cursor(terminal, 5, 0);
        assert_screen(terminal, "abcd\ne\n\n\n");
        window.close();
    });

    Test.add_func("/editing/view-scroll", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 3);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "1\n2\n3\n4\n5\nlong line");
        assert_cmpint(view.max_scroll_y, EQ, 3);
        assert_screen(terminal, "1\n2\n3");

        terminal.send("\x1b[6~");
        assert_cursor(terminal, 0, 2);
        terminal.send("\x1b[6~");
        assert_cursor(terminal, 0, 2);
        assert_screen(terminal, "3\n4\n5");

        // the wheel leaves the cursor behind, and typing goes back to it
        terminal.send("\x1b[<64;1;1M");
        settle();
        assert_screen(terminal, "1\n2\n3");
        int x, y;
        assert_false(terminal.get_cursor(out x, out y));
        terminal.send("\x1b[B\x1b[F");
        assert_cursor(terminal, 3, 2);
        assert_screen(terminal, "\n\nine");

        // the end of the text scrolls back into view when it gets shorter
        view.text = "1\n2";
        settle();
        assert_screen(terminal, "1\n2\n");
        window.close();
    });

    Test.add_func("/editing/scrollable", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 4);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "abcdefg\n2\n3\n4");
        view.border = new Glyph.Border.single();
        string[] notified = {};
        view.notify.connect((pspec) => notified += pspec.name);
        settle();

        // one more column than the text for the cursor
        assert_cmpint(view.max_scroll_x, EQ, 4);
        assert_cmpint(view.max_scroll_y, EQ, 2);
        assert_cmpint(view.view_width, EQ, 4);
        assert_cmpint(view.view_height, EQ, 2);
        assert_cmpstr(
            string.joinv(" ", notified),
            EQ,
            "view-width view-height max-scroll-x max-scroll-y"
        );

        view.scroll_x = 2;
        settle();
        assert_screen(terminal, "┌────┐\n│cdef│\n│    │\n└────┘");
        view.scroll_x = 99;
        settle();
        assert_cmpint(view.scroll_x, EQ, 4);
        window.close();
    });

    Test.add_func("/editing/view-click", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 4);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "ab\n日本", false);
        view.border = new Glyph.Border.single();
        settle();
        // the right half of 日, behind the border
        terminal.send("\x1b[<0;3;3M\x1b[<0;3;3m");
        assert_cmpint(view.cursor, EQ, 4);
        // after the end of a line
        terminal.send("\x1b[<0;7;2M\x1b[<0;7;2m");
        assert_cmpint(view.cursor, EQ, 2);
        window.close();
    });

    Test.add_func("/editing/arrows-in-viewport", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 2);
        var box = new Glyph.Box(VERTICAL);
        var input = new Glyph.Input("a");
        var view = new Glyph.TextView("b");
        box.append(input);
        box.append(view);
        box.append(text_of("c\nd"));
        var viewport = new Glyph.Viewport();
        viewport.child = box;
        var window = present(terminal, viewport);

        Glyph.Widget[] editables = { input, view };
        foreach (var editable in editables) {
            editable.grab_focus();
            terminal.send("\x1b[B\x1b[B");
            settle();
            assert_cmpint(viewport.scroll_y, EQ, 0);
        }
        window.close();
    });

    Test.add_func("/editing/in-viewport", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 2);
        var view = new Glyph.TextView("a\nb\nc\nd");
        var viewport = new Glyph.Viewport();
        viewport.child = view;
        var window = present(terminal, viewport);
        view.grab_focus();

        // the viewport shows all of its text, so it is the one to follow the cursor
        terminal.send("\x1b[1;5F");
        assert_cursor(terminal, 1, 1);
        assert_screen(terminal, "c\nd");
        terminal.send("\re");
        assert_cursor(terminal, 1, 1);
        assert_screen(terminal, "d\ne");
        window.close();
    });

    Test.add_func("/editing/typing", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window);

        terminal.send("héllo");
        assert_cmpstr(input.text, EQ, "héllo");
        assert_cmpint(input.cursor, EQ, 5);

        terminal.send("\x1b[D\x1b[DX");
        assert_cmpstr(input.text, EQ, "hélXlo");
        assert_cmpint(input.cursor, EQ, 4);

        terminal.send("\x1b[H\x7f\x1b[3~");
        assert_cmpstr(input.text, EQ, "élXlo");

        settle();
        assert_cmpstr(terminal.get_line(0), EQ, "élXlo");
        int x, y;
        assert_true(terminal.get_cursor(out x, out y));
        assert_cmpint(x, EQ, 0);
        window.close();
    });

    Test.add_func("/editing/graphemes", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window, FAMILY + "a");

        input.cursor = 2;
        terminal.send("\x7f");
        assert_cmpstr(input.text, EQ, FAMILY);
        terminal.send("\x7f");
        assert_cmpstr(input.text, EQ, "");
        window.close();
    });

    Test.add_func("/editing/cursor-to-end", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window, FAMILY + "ab");

        input.cursor = -1;
        assert_cmpint(input.cursor, EQ, 3);
        input.cursor = 1;
        input.selection_bound = -1;
        assert_cmpint(input.selection_bound, EQ, 3);
        assert_cmpint(input.cursor, EQ, 1);

        // one before the start is not the end when it comes from a key
        terminal.send("\x1b[H\x1b[D");
        assert_cmpint(input.cursor, EQ, 0);
        window.close();
    });

    Test.add_func("/editing/words", () => {
        var terminal = new Glyph.HeadlessTerminal(30, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window, "foo bar baz");
        input.cursor = 11;

        terminal.send("\x17");
        assert_cmpstr(input.text, EQ, "foo bar ");

        terminal.send("\x1b" + "b");
        assert_cmpint(input.cursor, EQ, 4);
        terminal.send("\x1b[1;5D");
        assert_cmpint(input.cursor, EQ, 0);
        terminal.send("\x1b[1;5C");
        assert_cmpint(input.cursor, EQ, 3);

        terminal.send("\x0b");
        assert_cmpstr(input.text, EQ, "foo");
        terminal.send("\x1b[HX\x05Y");
        assert_cmpstr(input.text, EQ, "XfooY");
        terminal.send("\x02\x15");
        assert_cmpstr(input.text, EQ, "Y");
        window.close();
    });

    Test.add_func("/editing/punctuation", () => {
        var terminal = new Glyph.HeadlessTerminal(30, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window, "a foo_b.bar(); c");

        int[] stops = {};
        for (int i = 0; i < 6; i++) {
            terminal.send("\x1b[1;5C");
            stops += input.cursor;
        }
        int[] ends = { 1, 7, 8, 11, 14, 16 };
        for (int i = 0; i < ends.length; i++) assert_cmpint(stops[i], EQ, ends[i]);

        input.cursor = 14;
        terminal.send("\x1b\x7f");
        assert_cmpstr(input.text, EQ, "a foo_b.bar c");
        // back to the space, as in a shell
        terminal.send("\x17");
        assert_cmpstr(input.text, EQ, "a  c");

        input.text = "foo.bar";
        var click = mouse(0, 5, 0) + mouse(0, 5, 0, true);
        terminal.send(click + click);
        assert_cmpint(input.selection_bound, EQ, 4);
        assert_cmpint(input.cursor, EQ, 7);
        window.close();
    });

    Test.add_func("/editing/select-all", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 2);
        Glyph.Window window;
        var view = focused_view(terminal, out window, "a\nb\nc\nd");
        view.cursor = 2;

        terminal.send("\x01");
        // without scrolling to the end, where the cursor is
        assert_cmpstr(selected_cells(terminal, 0), EQ, "##..");
        assert_screen(terminal, "a\nb");
        terminal.send("x");
        assert_cmpstr(view.text, EQ, "x");
        window.close();
    });

    Test.add_func("/editing/keys-stop", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window);

        var activated = 0;
        input.activate.connect(() => activated++);
        var reached = new Log();
        var keys = new Glyph.KeyController();
        keys.key_pressed.connect((event) => {
            reached.add(event.to_string());
            return false;
        });
        window.add_controller(keys);

        terminal.send("q\r\x1b[A");
        assert_cmpstr(input.text, EQ, "q");
        assert_cmpint(activated, EQ, 1);
        // keys the input does not use still bubble
        assert_cmpstr(reached.to_string(), EQ, "up");
        window.close();
    });

    Test.add_func("/editing/escape", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window);
        var escapes = 0;
        var keys = new Glyph.KeyController();
        keys.key_pressed.connect((event) => {
            if (event.key == ESCAPE) escapes++;
            return false;
        });
        window.add_controller(keys);

        terminal.send("a\x1b");
        assert_false(input.has_focus);
        assert_cmpint(escapes, EQ, 0);

        terminal.send("b\x1b");
        assert_cmpstr(input.text, EQ, "a");
        assert_cmpint(escapes, EQ, 1);
        window.close();
    });

    Test.add_func("/editing/paste", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 2);
        var box = new Glyph.Box(VERTICAL);
        var a = new Glyph.Input();
        var b = new Glyph.Input();
        box.append(a);
        box.append(b);
        var window = present(terminal, box);

        a.grab_focus();
        terminal.send("\x1b[200~one\ntwo\r\nthree\x1b[201~");
        assert_cmpstr(a.text, EQ, "one two three");
        assert_cmpstr(b.text, EQ, "");

        b.grab_focus();
        terminal.send("\x1b[200~x\x1b[201~");
        assert_cmpstr(a.text, EQ, "one two three");
        assert_cmpstr(b.text, EQ, "x");

        window.focus_widget = null;
        terminal.send("\x1b[200~y\x1b[201~");
        assert_cmpstr(b.text, EQ, "x");
        window.close();
    });

    Test.add_func("/editing/scroll", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window);

        terminal.send("abcdefgh");
        settle();
        assert_cmpstr(input.text, EQ, "abcdefgh");
        // the cursor sits in the last column after the text
        assert_cmpstr(terminal.get_line(0), EQ, "efgh");
        int x, y;
        terminal.get_cursor(out x, out y);
        assert_cmpint(x, EQ, 4);

        terminal.send("\x1b[H");
        settle();
        assert_cmpstr(terminal.get_line(0), EQ, "abcde");
        terminal.get_cursor(out x, out y);
        assert_cmpint(x, EQ, 0);
        window.close();
    });

    Test.add_func("/editing/click", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 4);
        var box = new Glyph.Box(VERTICAL);
        var other = new Glyph.Input("other");
        var input = new Glyph.Input("日本語");
        input.border = new Glyph.Border.single();
        box.append(other);
        box.append(input);
        var window = present(terminal, box);
        other.grab_focus();

        // the right half of 本 at cell 4 of the content, behind the border
        terminal.send("\x1b[<0;5;3M\x1b[<0;5;3m");
        assert_true(input.has_focus);
        assert_cmpint(input.cursor, EQ, 2);
        window.close();
    });

    Test.add_func("/editing/single-line", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        Glyph.Window window;
        var input = focused_input(terminal, out window, "ab\ncd\x1b");
        assert_cmpstr(input.text, EQ, "ab cd");
        assert_cmpstr(terminal.get_text(), EQ, "ab cd\n");

        input.text = "a\r\nb\tc\x07";
        assert_cmpstr(input.text, EQ, "a b\tc");
        window.close();
    });

    Test.add_func("/editing/number-format", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window);
        input.format = new Glyph.NumberInputFormat();

        terminal.send("a1-.5.e2");
        assert_cmpstr(input.text, EQ, "1.52");
        terminal.send("\x1b[H.-\x1b[H3-");
        assert_cmpstr(input.text, EQ, "-1.52");

        // a rejected character leaves the selection, which does not count as existing text
        input.cursor = -1;
        input.selection_bound = 0;
        terminal.send("x");
        assert_cmpstr(input.text, EQ, "-1.52");
        terminal.send("\x1b[200~$ -1,234.50\x1b[201~");
        assert_cmpstr(input.text, EQ, "-1234.50");
        assert_cmpint(input.cursor, EQ, 8);
        terminal.send("\x1a");
        assert_cmpstr(input.text, EQ, "-1.52");
        window.close();
    });

    Test.add_func("/editing/number-variants", () => {
        var format = new Glyph.NumberInputFormat();
        var input = new Glyph.Input() { format = format };
        string[] expected = { "-1.5", "1.5", "-15", "15" };
        Glyph.NumberInputVariant[] variants = {
            DECIMAL,
            UNSIGNED_DECIMAL,
            INTEGER,
            UNSIGNED_INTEGER,
        };
        for (int i = 0; i < variants.length; i++) {
            format.variant = variants[i];
            input.text = "-1.5";
            assert_cmpstr(input.text, EQ, expected[i]);
        }
    });

    Test.add_func("/editing/format-change", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window);
        var format = new Glyph.NumberInputFormat();

        terminal.send("a-1.5");
        input.format = format;
        assert_cmpstr(input.text, EQ, "-1.5");
        assert_cmpint(input.cursor, EQ, 4);

        terminal.send("\x7f\x7f");
        format.variant = UNSIGNED_INTEGER;
        assert_cmpstr(input.text, EQ, "1");
        // the decimal point does not come back
        terminal.send("\x1a");
        assert_cmpstr(input.text, EQ, "1");

        input.format = null;
        format.variant = INTEGER;
        terminal.send("x");
        assert_cmpstr(input.text, EQ, "1x");
        window.close();
    });

    Test.add_func("/editing/paste-suspended", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var application = application_with(terminal);
        var below = new Glyph.Window(application);
        var above = new Glyph.Window(application);
        var hidden = new Glyph.Input();
        var shown = new Glyph.Input();
        below.child = hidden;
        above.child = shown;

        present_root(below);
        assert_true(hidden.grab_focus());
        present_root(above);
        assert_true(shown.grab_focus());

        // only the root on screen gets what is pasted
        terminal.send("\x1b[200~hi\x1b[201~");
        assert_cmpstr(shown.text, EQ, "hi");
        assert_cmpstr(hidden.text, EQ, "");
        above.close();
        below.close();
    });

    Test.add_func("/editing/style-fills", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window, "ab");
        input.style = new Glyph.Style(null, new Glyph.PaletteColor(4));
        settle();

        // the whole field has the style, not only the cells holding text
        assert_true(Glyph.Style.same(terminal.get_style(0, 0), input.style));
        assert_true(Glyph.Style.same(terminal.get_style(9, 0), input.style));
        window.close();
    });
}
