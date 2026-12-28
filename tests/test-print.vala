void add_print_tests() {
    Test.add_func("/print/plain", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 2);

        // plain text needs no escape sequences, so it can go to files and pipes as is
        assert_cmpstr(terminal.print(text_of("hello")), CompareOperator.EQ, "hello");
        assert_cmpstr(terminal.print(text_of("a\nb")), CompareOperator.EQ, "a\nb");
        assert_cmpstr(terminal.print(new Glyph.Box()), CompareOperator.EQ, "");
    });

    Test.add_func("/print/size", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);

        // as wide as the content, and as tall, even taller than the terminal
        var box = column({ "ab", "c", "d", "e" });
        box.border = new Glyph.Border.ascii();
        assert_cmpstr(
            terminal.print(box),
            CompareOperator.EQ,
            "+--+\n|ab|\n|c |\n|d |\n|e |\n+--+"
        );

        // at most as wide as the terminal
        assert_cmpstr(
            terminal.print(wrapping_text("one two three four")),
            CompareOperator.EQ,
            "one two\nthree four"
        );

        // grapheme widths follow the terminal
        var family = new Glyph.Box();
        family.border = new Glyph.Border.ascii();
        family.append(text_of(FAMILY));
        var printed = terminal.print(family);
        assert_true(printed.has_prefix("+------+\n"));
        terminal.send("\x1b[?2027;1$y");
        assert_true(terminal.print(family).has_prefix("+--+\n"));
    });

    Test.add_func("/print/styles", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 2);
        var text = new Glyph.Text();
        text.append_span(new Glyph.Span("a "));
        var bold = new Glyph.Span("b");
        bold.style = new Glyph.Style(new Glyph.RgbColor(255, 0, 0), null, Glyph.Attributes.BOLD);
        bold.link = "https://example.com";
        text.append_span(bold);

        assert_cmpstr(
            terminal.print(text),
            CompareOperator.EQ,
            "a \x1b[0;1;38;2;255;0;0;49m\x1b]8;;https://example.com\x1b\\b\x1b]8;;\x1b\\\x1b[0m"
        );

        // colors follow the terminal's profile
        terminal.color_profile = Glyph.ColorProfile.NO_COLOR;
        assert_true(terminal.print(text).contains("\x1b[0;1;39;49m"));
    });

    Test.add_func("/print/shown", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 3);
        var box = column({ "one", "two" });
        box.border = new Glyph.Border.ascii();
        var window = present(terminal, box);
        assert_screen(terminal, "+----------+\n|one       |\n+----------+");

        // a widget on screen prints at its natural size, for another terminal
        var narrow = new Glyph.HeadlessTerminal(4, 1);
        assert_cmpstr(narrow.print(box), CompareOperator.EQ, "+--+\n|on|\n|tw|\n+--+");
        assert_cmpstr(terminal.print(box.get_children().nth_data(0)), CompareOperator.EQ, "one");

        // and the frame is laid out again as it was
        settle();
        terminal.send("\x1b[?2027;1$y");
        settle();
        assert_screen(terminal, "+----------+\n|one       |\n+----------+");
        window.close();
    });

    Test.add_func("/print/scrolled-text-view", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 3);
        var view = new Glyph.TextView("0\n1\n2\n3\n4\n5\n6\n7");
        var window = present(terminal, view);
        terminal.send(mouse(65, 0, 0));
        settle();
        assert_screen(terminal, "3\n4\n5");

        // printed whole, which leaves it where the user scrolled to
        assert_true(terminal.print(view).has_suffix("6\n7"));
        settle();
        assert_cmpint(view.scroll_y, CompareOperator.EQ, 3);
        assert_screen(terminal, "3\n4\n5");
        window.close();
    });
}
