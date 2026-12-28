// runs the main loop for `ms` milliseconds, during which ticks happen
void run_for(uint ms) {
    var loop = new MainLoop();
    Timeout.add(ms, () => {
        loop.quit();
        return Source.REMOVE;
    });
    loop.run();
}

void add_frame_tests() {
    Test.add_func("/frames/tick", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var text = text_of("0");
        var window = present(terminal, text);

        int64[] times = {};
        terminal.frame_clock.add_tick_callback((clock) => {
            times += clock.frame_time;
            set_content(text, times.length.to_string());
            return true;
        });
        run_for(200);

        assert_cmpint(times.length, CompareOperator.GE, 5);
        for (int i = 1; i < times.length; i++) assert_true(times[i] > times[i - 1]);
        assert_true(terminal.frame_clock.frame_time == times[times.length - 1]);
        // each frame shows what its tick callbacks changed
        assert_cmpstr(terminal.get_text(), CompareOperator.EQ, times.length.to_string());
        window.close();
    });

    Test.add_func("/frames/stop", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var clock = terminal.frame_clock;

        var returned = 0;
        clock.add_tick_callback(() => ++returned < 3);
        var removed = 0;
        var id = clock.add_tick_callback(() => {
            removed++;
            return true;
        });
        run_for(50);
        clock.remove_tick_callback(id);
        var removed_at = removed;
        run_for(100);

        assert_cmpint(returned, CompareOperator.EQ, 3);
        assert_cmpint(removed, CompareOperator.EQ, removed_at);
        assert_cmpint(removed_at, CompareOperator.GT, 0);
    });

    Test.add_func("/frames/without-window", () => {
        // animations need no widget or window, only the terminal's clock
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var ticks = 0;
        terminal.frame_clock.add_tick_callback(() => ++ticks < 5);
        run_for(150);
        assert_cmpint(ticks, CompareOperator.EQ, 5);
    });

    Test.add_func("/frames/only-changes", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var text = text_of("x");
        var window = present(terminal, text);
        terminal.take_output();

        // frames keep coming for the animation, but nothing on screen changes
        var id = terminal.frame_clock.add_tick_callback(() => true);
        run_for(80);
        assert_cmpstr(terminal.take_output(), CompareOperator.EQ, "");

        set_content(text, "y");
        run_for(40);
        assert_true(terminal.take_output().contains("y"));
        terminal.frame_clock.remove_tick_callback(id);
        window.close();
    });

    Test.add_func("/frames/change-while-drawing", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 1);
        var first = text_of("x");
        var second = text_of("y");
        var box = new Glyph.Box();
        box.append(first);
        box.append(second);
        var window = present(terminal, box);

        // a change made while a frame is laid out is shown by the frame after it
        second.notify["width"].connect(() => set_content(first, "xxxx"));
        set_content(second, "yy");
        settle();
        assert_cmpstr(terminal.get_text(), CompareOperator.EQ, "xxxxyy");
        window.close();
    });

    Test.add_func("/frames/removed-tick", () => {
        var clock = new Glyph.FrameClock();
        uint second = 0;
        var ran = 0;
        clock.add_tick_callback(() => {
            clock.remove_tick_callback(second);
            return false;
        });
        second = clock.add_tick_callback(() => {
            ran++;
            return false;
        });
        settle();

        // removed by the callback before it in the same frame
        assert_cmpint(ran, CompareOperator.EQ, 0);
    });
}
