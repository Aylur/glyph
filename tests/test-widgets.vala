Glyph.Button button_with(string label) {
    var button = new Glyph.Button();
    button.child = text_of(label);
    button.halign = Glyph.Align.START;
    button.valign = Glyph.Align.START;
    return button;
}

void add_widget_tests() {
    Test.add_func("/button/mouse", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var button = button_with("ok");
        var window = present(terminal, button);
        var clicks = 0;
        button.clicked.connect(() => clicks++);

        terminal.send(mouse(0, 1, 0));
        assert_true(button.pressed);
        assert_true(button.has_focus);
        assert_cmpint(clicks, CompareOperator.EQ, 0);
        terminal.send(mouse(0, 1, 0, true));
        assert_false(button.pressed);
        assert_cmpint(clicks, CompareOperator.EQ, 1);

        // released somewhere else
        terminal.send(mouse(0, 1, 0));
        terminal.send(mouse(0, 5, 1, true));
        assert_false(button.pressed);
        assert_cmpint(clicks, CompareOperator.EQ, 1);

        // the right button
        terminal.send(mouse(2, 1, 0));
        assert_false(button.pressed);
        terminal.send(mouse(2, 1, 0, true));
        assert_cmpint(clicks, CompareOperator.EQ, 1);
        window.close();
    });

    Test.add_func("/button/keys", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var button = button_with("ok");
        var input = new Glyph.Input();
        button.child = input;
        var window = present(terminal, button);
        var clicks = 0;
        button.clicked.connect(() => clicks++);

        button.grab_focus();
        terminal.send("\r");
        terminal.send(" ");
        assert_cmpint(clicks, CompareOperator.EQ, 2);
        // held down, with a modifier and another key
        terminal.send("\x1b[13;1:2u");
        terminal.send("\x1b[13;5u");
        terminal.send("x");
        assert_cmpint(clicks, CompareOperator.EQ, 2);

        input.grab_focus();
        terminal.send(" ");
        terminal.send("\r");
        assert_cmpint(clicks, CompareOperator.EQ, 2);
        assert_cmpstr(input.text, CompareOperator.EQ, " ");
        window.close();
    });

    Test.add_func("/spinner/spins", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 1);
        var spinner = new Glyph.Spinner({ "a", "bb" });
        spinner.interval = 20;
        var box = new Glyph.Box(Glyph.Orientation.HORIZONTAL);
        box.append(spinner);
        box.append(text_of("|"));
        var window = present(terminal, box);

        var seen = new GenericSet<string>(str_hash, str_equal);
        for (int i = 0; i < 20; i++) {
            run_for(10);
            seen.add(terminal.get_text());
        }
        // the text after it does not move
        assert_cmpuint(seen.length, CompareOperator.EQ, 2);
        assert_true(seen.contains("a |"));
        assert_true(seen.contains("bb|"));
        window.close();
    });

    Test.add_func("/spinner/frame-style", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 1);
        var spinner = new Glyph.Spinner({ "0", "1", "2" });
        spinner.interval = 10;
        var styles = new Glyph.Style[3];
        for (int i = 0; i < 3; i++) styles[i] = new Glyph.Style(new Glyph.PaletteColor((uint8)i));
        var steps = 0;
        spinner.frame.connect((step) => {
            steps++;
            spinner.style = styles[step % 3];
        });
        var window = present(terminal, spinner);
        while (steps == 0) MainContext.default().iteration(true);
        settle();

        // the style set for a frame is drawn together with its text
        for (int i = 0; i < 40; i++) {
            run_for(3);
            var shown = int.parse(terminal.get_text());
            assert_true(Glyph.Style.same(terminal.get_style(0, 0), styles[shown]));
        }
        assert_cmpint(steps, CompareOperator.GT, 3);
        window.close();
    });

    Test.add_func("/spinner/interval-change", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 1);
        var spinner = new Glyph.Spinner.dots();
        spinner.interval = 10;
        uint[] steps = {};
        spinner.frame.connect((step) => {
            steps += step;
            spinner.interval = steps.length % 2 == 0 ? 10 : 15;
        });
        var window = present(terminal, spinner);
        run_for(150);

        // continues from the step it was at, give or take steps missed under load
        assert_cmpint(steps.length, CompareOperator.GT, 3);
        for (int i = 1; i < steps.length; i++) {
            assert_true(steps[i] > steps[i - 1] && steps[i] - steps[i - 1] < 20);
        }
        window.close();
    });

    Test.add_func("/spinner/stops-when-hidden", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 1);
        var spinner = new Glyph.Spinner.dots();
        spinner.interval = 10;
        var window = present(terminal, spinner);
        run_for(50);

        spinner.visible = false;
        run_for(50);
        var frame_time = terminal.frame_clock.frame_time;
        run_for(100);
        assert_true(terminal.frame_clock.frame_time == frame_time);

        spinner.visible = true;
        run_for(50);
        assert_true(terminal.frame_clock.frame_time > frame_time);
        window.close();
    });
}
