Glyph.Application application_with(Glyph.Terminal terminal) {
    return (Glyph.Application)Object.new(typeof(Glyph.Application), "terminal", terminal);
}

Glyph.Window window_of(Glyph.Application application, string content) {
    var window = (Glyph.Window)Object.new(typeof(Glyph.Window), "application", application);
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
        assert_cmpint(application.get_roots().length, CompareOperator.EQ, 2);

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
        assert_cmpint(application.get_roots().length, CompareOperator.EQ, 1);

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
        assert_cmpint(application.run({ "glyph-tests" }), CompareOperator.EQ, 0);
        assert_cmpstr(shown, CompareOperator.EQ, "hi");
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
        assert_cmpint(application.run({ "glyph-tests" }), CompareOperator.EQ, 0);
        assert_false(terminal.active);
        assert_cmpint(application.get_roots().length, CompareOperator.EQ, 0);
    });

    Test.add_func("/application/foreign-root", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var application = application_with(terminal);
        var window = window_of(application, "app");
        present_root(window);

        // a root outside the application cannot take the terminal over
        var other = new Glyph.Window(terminal);
        try {
            other.present();
            assert_not_reached();
        } catch (Glyph.TerminalError error) {
            assert_true(error is Glyph.TerminalError.FAILED);
        }
        window.close();
    });
}
