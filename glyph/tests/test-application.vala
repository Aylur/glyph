Glyph.Application application_with(Glyph.Terminal terminal) {
    return (Glyph.Application)Object.new(typeof(Glyph.Application), "terminal", terminal);
}

Glyph.Window window_of(Glyph.Application application, string content) {
    var window = new Glyph.Window(application);
    window.child = text_of(content);
    return window;
}

void present_root(Glyph.Root root) {
    try {
        root.present();
    } catch (Glyph.TerminalError error) {
        assert_no_error(error);
    }
    settle();
}

void suspend(Glyph.Terminal terminal) {
    try {
        terminal.suspend();
    } catch (Glyph.TerminalError error) {
        assert_no_error(error);
    }
}

void add_application_tests() {
    Test.add_func("/application/stack", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var application = application_with(terminal);
        var a = window_of(application, "a");
        var b = window_of(application, "b");
        assert_true(a.terminal == terminal);

        present_root(a);
        assert_screen(terminal, "a");

        // presenting another root of the application puts it on top
        present_root(b);
        assert_screen(terminal, "b");
        assert_true(application.get_active_root() == b);
        assert_cmpint(application.get_roots().length, EQ, 2);

        // and closing it presents the one below again
        b.close();
        settle();
        assert_screen(terminal, "a");
        assert_true(application.get_active_root() == a);

        // an open root moves back to the top
        present_root(b);
        present_root(a);
        assert_screen(terminal, "a");
        assert_true(application.get_roots()[0] == b);

        // closing one below the top leaves the screen alone
        b.close();
        settle();
        assert_screen(terminal, "a");
        assert_cmpint(application.get_roots().length, EQ, 1);

        a.close();
        assert_false(terminal.active);
        assert_null(application.get_active_root());
    });

    Test.add_func("/application/run", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var application = application_with(terminal);
        Glyph.Window? window = null;
        var shown = "";

        application.activate.connect(() => {
            window = window_of(application, "hi");
            present_root(window);
            shown = terminal.get_text();
            Idle.add(() => {
                window.close();
                return Source.REMOVE;
            });
        });

        // runs while a root is open
        assert_cmpint(application.run({ "glyph-tests" }), EQ, 0);
        assert_cmpstr(shown, EQ, "hi");
        assert_false(terminal.active);
    });

    Test.add_func("/application/signals", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var application = application_with(terminal);

        application.activate.connect(() => {
            present_root(window_of(application, "a"));
            present_root(window_of(application, "b"));
            Idle.add(() => {
                terminal.interrupted();
                return Source.REMOVE;
            });
        });

        // SIGINT quits, closing every root without presenting the ones below again
        assert_cmpint(application.run({ "glyph-tests" }), EQ, 0);
        assert_false(terminal.active);
        assert_cmpint(application.get_roots().length, EQ, 0);
    });

    Test.add_func("/application/suspend", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var application = application_with(terminal);
        var a = window_of(application, "a");
        var b = window_of(application, "b");
        present_root(a);
        suspend(terminal);

        // roots wait for the terminal, the one on top is drawn
        present_root(b);
        assert_false(terminal.active);
        assert_true(application.get_active_root() == b);
        terminal.resume();
        settle();
        assert_screen(terminal, "b");

        suspend(terminal);
        b.close();
        assert_false(terminal.active);
        terminal.resume();
        settle();
        assert_screen(terminal, "a");
        a.close();
    });

    Test.add_func("/application/suspend-quit", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var application = application_with(terminal);
        var timed_out = false;
        application.activate.connect(() => {
            var window = window_of(application, "a");
            present_root(window);
            suspend(terminal);
            // stays running without any root
            window.close();
            Timeout.add(50, () => {
                timed_out = true;
                terminal.terminated();
                return Source.REMOVE;
            });
        });

        assert_cmpint(application.run({ "glyph-tests" }), EQ, 0);
        assert_true(timed_out);
        assert_false(terminal.suspended);
        assert_false(terminal.active);
    });

    Test.add_func("/application/foreign-root", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var application = application_with(terminal);
        var window = window_of(application, "app");
        present_root(window);

        // a root outside the application cannot take the terminal over
        var other = new Glyph.Window.for_terminal(terminal);
        try {
            other.present();
            assert_not_reached();
        } catch (Glyph.TerminalError error) {
            assert_true(error is Glyph.TerminalError.FAILED);
        }
        window.close();
    });
}
