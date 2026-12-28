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

void add_editing_tests() {
    Test.add_func("/editing/typing", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window);

        terminal.send("héllo");
        assert_cmpstr(input.text, CompareOperator.EQ, "héllo");
        assert_cmpint(input.cursor, CompareOperator.EQ, 5);

        terminal.send("\x1b[D\x1b[DX");
        assert_cmpstr(input.text, CompareOperator.EQ, "hélXlo");
        assert_cmpint(input.cursor, CompareOperator.EQ, 4);

        terminal.send("\x1b[H\x7f\x1b[3~");
        assert_cmpstr(input.text, CompareOperator.EQ, "élXlo");

        settle();
        assert_cmpstr(terminal.get_line(0), CompareOperator.EQ, "élXlo");
        int x, y;
        assert_true(terminal.get_cursor(out x, out y));
        assert_cmpint(x, CompareOperator.EQ, 0);
        window.close();
    });

    Test.add_func("/editing/graphemes", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window, FAMILY + "a");

        input.cursor = 2;
        terminal.send("\x7f");
        assert_cmpstr(input.text, CompareOperator.EQ, FAMILY);
        terminal.send("\x7f");
        assert_cmpstr(input.text, CompareOperator.EQ, "");
        window.close();
    });

    Test.add_func("/editing/words", () => {
        var terminal = new Glyph.HeadlessTerminal(30, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window, "foo bar baz");
        input.cursor = 11;

        terminal.send("\x17");
        assert_cmpstr(input.text, CompareOperator.EQ, "foo bar ");

        terminal.send("\x1b" + "b");
        assert_cmpint(input.cursor, CompareOperator.EQ, 4);
        terminal.send("\x1b[1;5D");
        assert_cmpint(input.cursor, CompareOperator.EQ, 0);
        terminal.send("\x1b[1;5C");
        assert_cmpint(input.cursor, CompareOperator.EQ, 3);

        terminal.send("\x0b");
        assert_cmpstr(input.text, CompareOperator.EQ, "foo");
        terminal.send("\x01X\x05Y");
        assert_cmpstr(input.text, CompareOperator.EQ, "XfooY");
        terminal.send("\x02\x15");
        assert_cmpstr(input.text, CompareOperator.EQ, "Y");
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
        assert_cmpstr(input.text, CompareOperator.EQ, "q");
        assert_cmpint(activated, CompareOperator.EQ, 1);
        // keys the input does not use still bubble
        assert_cmpstr(reached.to_string(), CompareOperator.EQ, "up");
        window.close();
    });

    Test.add_func("/editing/paste", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 2);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var a = new Glyph.Input();
        var b = new Glyph.Input();
        box.append(a);
        box.append(b);
        var window = present(terminal, box);

        a.grab_focus();
        terminal.send("\x1b[200~one\ntwo\r\nthree\x1b[201~");
        assert_cmpstr(a.text, CompareOperator.EQ, "one two three");
        assert_cmpstr(b.text, CompareOperator.EQ, "");

        b.grab_focus();
        terminal.send("\x1b[200~x\x1b[201~");
        assert_cmpstr(a.text, CompareOperator.EQ, "one two three");
        assert_cmpstr(b.text, CompareOperator.EQ, "x");

        window.focus_widget = null;
        terminal.send("\x1b[200~y\x1b[201~");
        assert_cmpstr(b.text, CompareOperator.EQ, "x");
        window.close();
    });

    Test.add_func("/editing/scroll", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        Glyph.Window window;
        var input = focused_input(terminal, out window);

        terminal.send("abcdefgh");
        settle();
        assert_cmpstr(input.text, CompareOperator.EQ, "abcdefgh");
        // the cursor sits in the last column after the text
        assert_cmpstr(terminal.get_line(0), CompareOperator.EQ, "efgh");
        int x, y;
        terminal.get_cursor(out x, out y);
        assert_cmpint(x, CompareOperator.EQ, 4);

        terminal.send("\x1b[H");
        settle();
        assert_cmpstr(terminal.get_line(0), CompareOperator.EQ, "abcde");
        terminal.get_cursor(out x, out y);
        assert_cmpint(x, CompareOperator.EQ, 0);
        window.close();
    });

    Test.add_func("/editing/click", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 4);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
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
        assert_cmpint(input.cursor, CompareOperator.EQ, 2);
        window.close();
    });

    Test.add_func("/editing/single-line", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        Glyph.Window window;
        var input = focused_input(terminal, out window, "ab\ncd\x1b");
        assert_cmpstr(input.text, CompareOperator.EQ, "ab cd");
        assert_cmpstr(terminal.get_text(), CompareOperator.EQ, "ab cd\n");

        input.text = "a\r\nb\tc\x07";
        assert_cmpstr(input.text, CompareOperator.EQ, "a b\tc");
        window.close();
    });

    Test.add_func("/editing/paste-suspended", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var application = application_with(terminal);
        var below = (Glyph.Window)Object.new(typeof(Glyph.Window), "application", application);
        var above = (Glyph.Window)Object.new(typeof(Glyph.Window), "application", application);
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
        assert_cmpstr(shown.text, CompareOperator.EQ, "hi");
        assert_cmpstr(hidden.text, CompareOperator.EQ, "");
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
