// SGR mouse report for the 0-based cell `x`, `y`
string mouse(int button, int x, int y, bool release = false) {
    return "\x1b[<%d;%d;%d%c".printf(button, x + 1, y + 1, release ? 'm' : 'M');
}

class Log {
    public string[] entries = {};

    public void add(string entry) {
        entries += entry;
    }

    public string to_string() {
        return string.joinv(", ", entries);
    }
}

Glyph.ClickController recording_click(string name, Log log, bool stop = false) {
    var click = new Glyph.ClickController();
    click.pressed.connect((event, x, y) => {
        log.add("%s pressed %d,%d".printf(name, x, y));
        return stop;
    });
    click.released.connect((event, x, y) => {
        log.add("%s released %d,%d".printf(name, x, y));
        return stop;
    });
    return click;
}

void add_event_tests() {
    Test.add_func("/events/click-bubbles", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 3);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        box.border = new Glyph.Border.single();
        var text = text_of("hello");
        box.append(text);
        var window = present(terminal, box);

        var log = new Log();
        box.add_controller(recording_click("box", log));
        text.add_controller(recording_click("text", log));

        terminal.send(mouse(0, 2, 1));
        assert_cmpstr(log.to_string(), CompareOperator.EQ, "text pressed 1,0, box pressed 2,1");

        // a press on the border only reaches the box
        log.entries = {};
        terminal.send(mouse(0, 0, 0));
        assert_cmpstr(log.to_string(), CompareOperator.EQ, "box pressed 0,0");
        window.close();
    });

    Test.add_func("/events/stop-and-capture", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var text = text_of("hello");
        box.append(text);
        var window = present(terminal, box);

        var log = new Log();
        var capture = recording_click("box capture", log);
        capture.propagation_phase = Glyph.PropagationPhase.CAPTURE;
        box.add_controller(capture);
        box.add_controller(recording_click("box", log));
        text.add_controller(recording_click("text", log, true));

        terminal.send(mouse(0, 1, 0));
        assert_cmpstr(
            log.to_string(),
            CompareOperator.EQ,
            "box capture pressed 1,0, text pressed 1,0"
        );

        // TARGET controllers only see events aimed at their own widget
        log.entries = {};
        var target_only = recording_click("box target", log);
        target_only.propagation_phase = Glyph.PropagationPhase.TARGET;
        box.remove_controller(capture);
        box.add_controller(target_only);
        terminal.send(mouse(0, 1, 0));
        assert_cmpstr(log.to_string(), CompareOperator.EQ, "text pressed 1,0");
        window.close();
    });

    Test.add_func("/events/release-goes-to-press", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var a = text_of("aaa");
        var b = text_of("bbb");
        box.append(a);
        box.append(b);
        var window = present(terminal, box);

        var log = new Log();
        a.add_controller(recording_click("a", log));
        b.add_controller(recording_click("b", log));

        terminal.send(mouse(0, 1, 0));
        terminal.send(mouse(0, 1, 1, true));
        assert_cmpstr(log.to_string(), CompareOperator.EQ, "a pressed 1,0, a released 1,1");

        // a controller filtering for another button sees nothing
        log.entries = {};
        var right = recording_click("right", log);
        right.button = Glyph.MouseButton.RIGHT;
        b.add_controller(right);
        terminal.send(mouse(0, 0, 1));
        terminal.send(mouse(2, 0, 1));
        assert_cmpstr(
            log.to_string(),
            CompareOperator.EQ,
            "b pressed 0,0, b pressed 0,0, right pressed 0,0"
        );
        window.close();
    });

    Test.add_func("/events/span", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var text = new Glyph.Text();
        var plain = new Glyph.Span("ab ");
        var link = new Glyph.Span("link");
        text.append_span(plain);
        text.append_span(link);
        var window = present(terminal, text);

        var log = new Log();
        link.add_controller(recording_click("link", log));
        text.add_controller(recording_click("text", log));

        terminal.send(mouse(0, 4, 0));
        assert_cmpstr(log.to_string(), CompareOperator.EQ, "link pressed 4,0, text pressed 4,0");

        log.entries = {};
        terminal.send(mouse(0, 1, 0));
        assert_cmpstr(log.to_string(), CompareOperator.EQ, "text pressed 1,0");
        window.close();
    });

    Test.add_func("/events/motion", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var a = text_of("aaa");
        var b = text_of("bbb");
        box.append(a);
        box.append(b);
        var window = present(terminal, box);

        string[] log = {};
        Glyph.Widget[] widgets = { box, a, b };
        string[] names = { "box", "a", "b" };
        for (int i = 0; i < widgets.length; i++) {
            var name = names[i];
            var motion = new Glyph.MotionController();
            motion.enter.connect((x, y) => log += "%s enter %d,%d".printf(name, x, y));
            motion.leave.connect(() => log += name + " leave");
            motion.motion.connect((x, y) => log += "%s motion".printf(name));
            widgets[i].add_controller(motion);
        }

        terminal.send(mouse(35, 1, 0));
        assert_cmpstr(
            string.joinv(", ", log),
            CompareOperator.EQ,
            "box enter 1,0, a enter 1,0, box motion, a motion"
        );

        log = {};
        terminal.send(mouse(35, 1, 1));
        assert_cmpstr(
            string.joinv(", ", log),
            CompareOperator.EQ,
            "a leave, b enter 1,0, box motion, b motion"
        );

        log = {};
        window.close();
        assert_cmpstr(string.joinv(", ", log), CompareOperator.EQ, "box leave, b leave");
    });

    Test.add_func("/events/scroll", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var text = text_of("hello");
        var window = present(terminal, text);

        string[] log = {};
        var scroll = new Glyph.ScrollController();
        scroll.scroll.connect((dx, dy) => {
            log += "%d,%d".printf(dx, dy);
            return true;
        });
        text.add_controller(scroll);

        terminal.send(mouse(64, 0, 0) + mouse(65, 0, 0) + mouse(66, 0, 0) + mouse(67, 0, 0));
        assert_cmpstr(string.joinv(" ", log), CompareOperator.EQ, "0,-1 0,1 -1,0 1,0");
        window.close();
    });

    Test.add_func("/events/keys", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        var text = text_of("hello");
        box.append(text);
        var window = present(terminal, box);

        string[] log = {};
        Glyph.Widget[] widgets = { window, box, text };
        string[] names = { "window", "box", "text" };
        for (int i = 0; i < widgets.length; i++) {
            var name = names[i];
            var keys = new Glyph.KeyController();
            keys.key_pressed.connect((event) => {
                log += "%s %s".printf(name, event.to_string());
                return event.to_string() == "q" && name == "box";
            });
            keys.key_released.connect((event) => {
                log += "%s released %s".printf(name, event.to_string());
                return false;
            });
            widgets[i].add_controller(keys);
        }

        // without a focus widget keys go to the root
        terminal.send("a");
        assert_cmpstr(string.joinv(", ", log), CompareOperator.EQ, "window a");

        log = {};
        window.focus_widget = text;
        terminal.send("a\x1b[97;1:3u");
        assert_cmpstr(
            string.joinv(", ", log),
            CompareOperator.EQ,
            "text a, box a, window a, text released a, box released a, window released a"
        );

        log = {};
        terminal.send("q");
        assert_cmpstr(string.joinv(", ", log), CompareOperator.EQ, "text q, box q");

        // a focus widget outside of the root is ignored
        log = {};
        window.focus_widget = text_of("elsewhere");
        terminal.send("a");
        assert_cmpstr(string.joinv(", ", log), CompareOperator.EQ, "window a");
        window.close();
    });

    Test.add_func("/events/controller-outlives-owner", () => {
        var click = new Glyph.ClickController();
        Glyph.Widget? widget = new Glyph.Box();
        widget.add_controller(click);
        widget = null;
        assert_null(click.owner);

        var motion = new Glyph.MotionController();
        Glyph.Span? span = new Glyph.Span("a");
        span.add_controller(motion);
        span = null;
        assert_null(motion.owner);

        // and can be added to another one
        var box = new Glyph.Box();
        box.add_controller(click);
        assert_true(click.owner == box);
    });

    Test.add_func("/events/hovered-window-freed", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 2);
        Glyph.Window? window = present(terminal, text_of("a"));
        void* watched = window;
        window.add_weak_pointer(&watched);
        terminal.send(mouse(35, 0, 0) + mouse(0, 0, 0));
        settle();

        // what is under the pointer or pressed does not keep the window
        window = null;
        assert_null(watched);
        assert_false(terminal.alternate_screen);
    });
}
