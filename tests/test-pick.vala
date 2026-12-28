void add_pick_tests() {
    Test.add_func("/pick/nested", () => {
        var terminal = new Glyph.HeadlessTerminal(20, 6);
        var outer = new Glyph.Box(Glyph.Orientation.HORIZONTAL);
        outer.border = new Glyph.Border.single();
        outer.padding = new Glyph.Edges(0, 0, 0, 1);
        var text = text_of("ab");
        var inner = new Glyph.Box(Glyph.Orientation.VERTICAL);
        inner.border = new Glyph.Border.single();
        inner.width_request = 6;
        outer.append(text);
        outer.append(inner);
        var window = present(terminal, outer);

        assert_true(window.pick(0, 0) == outer); // border
        assert_true(window.pick(1, 1) == outer); // padding
        assert_true(window.pick(2, 1) == text); // a Text, not its span
        assert_true(window.pick(3, 1) == text);
        assert_true(window.pick(4, 1) == inner); // border of the inner box
        assert_true(window.pick(6, 2) == inner);
        assert_true(window.pick(12, 1) == outer); // content box without a child
        assert_null(window.pick(20, 0));
        assert_null(window.pick(-1, 0));

        assert_true(text.contains(0, 0));
        assert_false(text.contains(2, 0));

        inner.visible = false;
        settle();
        assert_true(window.pick(4, 1) == outer);
        assert_false(inner.contains(0, 0));
        window.close();
    });

    Test.add_func("/pick/clipped", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 3);
        var outer = new Glyph.Box(Glyph.Orientation.VERTICAL);
        outer.border = new Glyph.Border.single();
        var row = new Glyph.Box(Glyph.Orientation.HORIZONTAL);
        var first = text_of("aaaa");
        var second = text_of("bbbb");
        first.width_request = 4;
        second.width_request = 4;
        row.append(first);
        row.append(second);
        outer.append(row);
        var window = present(terminal, outer);

        // `second` is allocated past the content box of `outer`, where it is not drawn
        assert_cmpint(second.x, CompareOperator.EQ, 4);
        assert_true(window.pick(5, 1) == second);
        assert_true(window.pick(7, 1) == outer);
        window.close();
    });

    Test.add_func("/pick/span", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 3);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        box.border = new Glyph.Border.single();
        box.padding = new Glyph.Edges(0, 0, 0, 1);
        var text = new Glyph.Text();
        var a = new Glyph.Span("ab ");
        var b = new Glyph.Span("cd");
        text.append_span(a);
        text.append_span(b);
        box.append(text);
        var window = present(terminal, box);

        // the window's cell 5 is the `c` of "ab cd"
        var picked = window.pick(5, 1);
        assert_true(picked == text);

        int x, y;
        assert_true(window.translate_coordinates(picked, 5, 1, out x, out y));
        assert_cmpint(x, CompareOperator.EQ, 3);
        assert_cmpint(y, CompareOperator.EQ, 0);
        assert_true(text.get_span_at(x, y) == b);

        assert_true(window.translate_coordinates(picked, 2, 1, out x, out y));
        assert_true(text.get_span_at(x, y) == a);

        // or in one step, down to the span
        assert_true(window.pick_target(5, 1) == b);
        assert_true(window.pick_target(0, 1) == box);
        assert_true(window.pick_target(9, 1) == text); // past the end of the text
        assert_null(window.pick_target(20, 1));

        // and back
        assert_true(text.translate_coordinates(window, 0, 0, out x, out y));
        assert_cmpint(x, CompareOperator.EQ, 2);
        assert_cmpint(y, CompareOperator.EQ, 1);

        assert_false(
            text.translate_coordinates(
                new Glyph.Box(Glyph.Orientation.VERTICAL),
                0,
                0,
                out x,
                out y
            )
        );
        window.close();
    });
}
