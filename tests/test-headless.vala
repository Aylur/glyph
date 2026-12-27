void settle() {
    while (MainContext.default().iteration(false)) {}
}

Glyph.Window present(Glyph.HeadlessTerminal terminal, Glyph.Widget child) {
    var window = new Glyph.Window(terminal);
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
    Test.add_func("/headless/text", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var window = present(terminal, new Glyph.Text("hello"));
        assert_cmpstr(terminal.get_text(), CompareOperator.EQ, "hello\n");
        window.close();
    });

    Test.add_func("/headless/box-and-border", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 4);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        box.border = new Glyph.Border.rounded();
        box.append(new Glyph.Text("one"));
        box.append(new Glyph.Text("日本"));
        var window = present(terminal, box);

        assert_cmpstr(
            terminal.get_text(),
            CompareOperator.EQ,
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
        var text = new Glyph.Text("hi");
        text.style = new Glyph.Style(new Glyph.RgbColor.hex(0x89b4fa), null, Glyph.Attributes.BOLD);
        var window = present(terminal, text);

        var style = terminal.get_style(0, 0);
        assert_nonnull(style);
        assert_true(style.equal(text.style));
        assert_null(terminal.get_style(3, 0));
        window.close();
    });

    Test.add_func("/headless/redraw-only-changes", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var text = new Glyph.Text("abc");
        var window = present(terminal, text);
        terminal.take_output();

        text.content = "abd";
        settle();
        assert_cmpstr(terminal.get_text(), CompareOperator.EQ, "abd");

        var output = terminal.take_output();
        assert_true(output.contains("d"));
        assert_false(output.contains("ab"));
        window.close();
    });

    Test.add_func("/headless/resize", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        var box = new Glyph.Box(Glyph.Orientation.HORIZONTAL);
        box.border = new Glyph.Border.single();
        var window = present(terminal, box);

        terminal.resize(6, 2);
        settle();
        assert_cmpstr(terminal.get_text(), CompareOperator.EQ, "┌────┐\n└────┘");
        window.close();
    });

    Test.add_func("/headless/detection", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var window = present(terminal, new Glyph.Text(""));
        assert_true(terminal.detected);
        assert_false(terminal.kitty_keyboard);
        assert_null(terminal.program);

        terminal.send("\x1b[?1u\x1b[?2026;2$y\x1bP>|test(1.0)\x1b\\");
        assert_true(terminal.kitty_keyboard);
        assert_true(terminal.synchronized_output);
        assert_false(terminal.grapheme_clusters);
        assert_cmpstr(terminal.program, CompareOperator.EQ, "test(1.0)");
        window.close();
    });

    Test.add_func("/headless/input", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        string[] keys = {};
        string? pasted = null;
        terminal.key_pressed.connect((event) => keys += event.to_string());
        terminal.pasted.connect((text) => pasted = text);
        var window = present(terminal, new Glyph.Text(""));

        terminal.send("a\x1b\x1b[1;5C\x1b[200~xy\x1b[201~");
        assert_cmpstr(string.joinv(" ", keys), CompareOperator.EQ, "a escape ctrl+right");
        assert_cmpstr(pasted, CompareOperator.EQ, "xy");
        window.close();
    });

    Test.add_func("/headless/key-release", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        string[] pressed = {};
        string[] released = {};
        terminal.key_pressed.connect((event) => pressed += event.to_string());
        terminal.key_released.connect((event) => released += event.to_string());
        var window = present(terminal, new Glyph.Text(""));
        assert_true(terminal.take_output().contains("\x1b[>3u"));

        terminal.send("a\x1b[97;1:2u\x1b[97;1:3u\x1b[1;5:3A");
        assert_cmpstr(string.joinv(" ", pressed), CompareOperator.EQ, "a a");
        assert_cmpstr(string.joinv(" ", released), CompareOperator.EQ, "a ctrl+up");
        window.close();
    });
}
