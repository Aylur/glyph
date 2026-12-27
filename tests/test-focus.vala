class Entry : Glyph.Text, Glyph.Editable {
    public bool has_cursor = true;
    public int cursor = 0;

    public bool get_cursor_position(out int x, out int y) {
        x = cursor;
        y = 0;
        return has_cursor;
    }

    public void move(int cursor, bool has_cursor = true) {
        this.cursor = cursor;
        this.has_cursor = has_cursor;
        queue_draw();
    }
}

Glyph.Text focusable_text(string content) {
    var text = text_of(content);
    text.focusable = true;
    return text;
}

void add_focus_tests() {
    Test.add_func("/focus/grab", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var a = focusable_text("a");
        var plain = text_of("plain");
        box.append(a);
        box.append(plain);

        // not part of a root yet
        assert_false(a.grab_focus());
        var window = present(terminal, box);

        assert_false(plain.grab_focus());
        assert_true(a.grab_focus());
        assert_true(window.focus_widget == a);
        assert_true(a.has_focus);

        a.visible = false;
        assert_null(window.focus_widget);
        assert_false(a.has_focus);
        assert_false(a.grab_focus());

        a.visible = true;
        assert_true(a.grab_focus());
        box.remove(a);
        assert_null(window.focus_widget);
        assert_false(a.has_focus);
        window.close();
    });

    Test.add_func("/focus/controller", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        var outer = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var inner = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var a = focusable_text("a");
        var b = focusable_text("b");
        inner.append(a);
        outer.append(inner);
        outer.append(b);
        var window = present(terminal, outer);

        var log = new Log();
        Glyph.Widget[] widgets = { outer, inner, a, b };
        string[] names = { "outer", "inner", "a", "b" };
        for (int i = 0; i < widgets.length; i++) {
            var name = names[i];
            var focus = new Glyph.FocusController();
            focus.enter.connect(() => log.add(name + " enter"));
            focus.leave.connect(() => log.add(name + " leave"));
            widgets[i].add_controller(focus);
        }

        a.grab_focus();
        assert_cmpstr(log.to_string(), CompareOperator.EQ, "outer enter, inner enter, a enter");

        log.entries = {};
        b.grab_focus();
        assert_cmpstr(log.to_string(), CompareOperator.EQ, "a leave, inner leave, b enter");
        window.close();
    });

    Test.add_func("/focus/tab", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 5);
        var outer = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var inner = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var a = focusable_text("a");
        var b = focusable_text("b");
        var hidden = focusable_text("hidden");
        var c = focusable_text("c");
        hidden.visible = false;
        outer.append(a);
        inner.append(b);
        inner.append(hidden);
        outer.append(inner);
        outer.append(text_of("plain"));
        outer.append(c);
        var window = present(terminal, outer);

        terminal.send("\t");
        assert_true(window.focus_widget == a);
        terminal.send("\t");
        assert_true(window.focus_widget == b);
        terminal.send("\t");
        assert_true(window.focus_widget == c);
        terminal.send("\t");
        assert_true(window.focus_widget == a);

        // shift+tab goes back
        terminal.send("\x1b[Z");
        assert_true(window.focus_widget == c);

        // a handler stopping tab keeps the focus where it is
        var keys = new Glyph.KeyController();
        keys.key_pressed.connect((event) => event.key == Glyph.Key.TAB);
        c.add_controller(keys);
        terminal.send("\t");
        assert_true(window.focus_widget == c);
        window.close();
    });

    Test.add_func("/focus/cursor", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        box.border = new Glyph.Border.single();
        var entry = new Entry();
        entry.append_span(new Glyph.Span("abc"));
        entry.focusable = true;
        entry.padding = new Glyph.Edges(0, 0, 0, 1);
        entry.cursor = 2;
        box.append(entry);
        var plain = focusable_text("plain");
        box.append(plain);
        var window = present(terminal, box);

        int x, y;
        assert_false(terminal.get_cursor(out x, out y));

        entry.grab_focus();
        settle();
        assert_true(terminal.get_cursor(out x, out y));
        // border, padding, then two cells into the content
        assert_cmpint(x, CompareOperator.EQ, 4);
        assert_cmpint(y, CompareOperator.EQ, 1);

        entry.move(0);
        settle();
        assert_true(terminal.get_cursor(out x, out y));
        assert_cmpint(x, CompareOperator.EQ, 2);

        entry.move(0, false);
        settle();
        assert_false(terminal.get_cursor(out x, out y));

        // widgets that are not editable never show it
        entry.move(1);
        plain.grab_focus();
        settle();
        assert_false(terminal.get_cursor(out x, out y));
        window.close();
    });
}
