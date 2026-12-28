Glyph.TimedAnimation timed(Glyph.FrameClock clock, uint duration, Log values) {
    var animation = new Glyph.TimedAnimation(clock, 0, 10, duration);
    animation.notify["value"].connect((object, pspec) => {
        values.add("%.1f".printf(((Glyph.Animation)object).value));
    });
    return animation;
}

void add_animation_tests() {
    Test.add_func("/animations/bezier", () => {
        var linear = new Glyph.CubicBezier.linear();
        assert_cmpfloat_with_epsilon(linear.transform(0.3), 0.3, 1e-6);

        var ease_in_out = new Glyph.CubicBezier.ease_in_out();
        assert_cmpfloat_with_epsilon(ease_in_out.transform(0), 0, 1e-9);
        assert_cmpfloat_with_epsilon(ease_in_out.transform(1), 1, 1e-9);
        // symmetric around the middle
        assert_cmpfloat_with_epsilon(ease_in_out.transform(0.5), 0.5, 1e-5);
        assert_cmpfloat_with_epsilon(
            ease_in_out.transform(0.2) + ease_in_out.transform(0.8),
            1,
            1e-5
        );

        // ease in starts slow, ease out starts fast
        assert_true(new Glyph.CubicBezier.ease_in().transform(0.25) < 0.25);
        assert_true(new Glyph.CubicBezier.ease_out().transform(0.25) > 0.25);

        var previous = 0.0;
        for (var t = 0.05; t <= 1; t += 0.05) {
            var value = new Glyph.CubicBezier.ease().transform(t);
            assert_true(value >= previous);
            previous = value;
        }
    });

    Test.add_func("/animations/timed", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 1);
        var values = new Log();
        var animation = timed(terminal.frame_clock, 100, values);
        animation.easing = new Glyph.CubicBezier.linear();
        var done = 0;
        animation.done.connect(() => done++);

        assert_true(animation.state == Glyph.AnimationState.IDLE);
        animation.play();
        assert_true(animation.state == Glyph.AnimationState.PLAYING);
        assert_cmpfloat(animation.value, CompareOperator.EQ, 0);
        run_for(200);

        assert_true(animation.state == Glyph.AnimationState.FINISHED);
        assert_cmpfloat(animation.value, CompareOperator.EQ, 10);
        assert_cmpint(done, CompareOperator.EQ, 1);
        // the handler saw every value, rising from start to end
        assert_cmpstr(values.entries[0], CompareOperator.EQ, "0.0");
        assert_cmpstr(values.entries[values.entries.length - 1], CompareOperator.EQ, "10.0");
        assert_cmpint(values.entries.length, CompareOperator.GT, 3);
        for (int i = 1; i < values.entries.length; i++) {
            assert_true(double.parse(values.entries[i]) >= double.parse(values.entries[i - 1]));
        }
    });

    Test.add_func("/animations/pause", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 1);
        var animation = timed(terminal.frame_clock, 150, new Log());
        animation.play();
        run_for(50);
        animation.pause();
        var paused_value = animation.value;
        assert_true(animation.state == Glyph.AnimationState.PAUSED);
        assert_true(paused_value > 0 && paused_value < 10);

        run_for(200);
        assert_cmpfloat(animation.value, CompareOperator.EQ, paused_value);

        // continues where it stopped instead of jumping ahead by the time paused
        animation.resume();
        run_for(30);
        assert_true(animation.state == Glyph.AnimationState.PLAYING);
        run_for(200);
        assert_true(animation.state == Glyph.AnimationState.FINISHED);
    });

    Test.add_func("/animations/reset-and-replay", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 1);
        var values = new Log();
        var animation = timed(terminal.frame_clock, 100, values);
        animation.play();
        run_for(40);
        animation.reset();
        assert_true(animation.state == Glyph.AnimationState.IDLE);
        assert_cmpfloat(animation.value, CompareOperator.EQ, 0);

        var count = values.entries.length;
        run_for(80);
        assert_cmpint(values.entries.length, CompareOperator.EQ, count);

        // play after finishing starts over
        animation.play();
        run_for(200);
        assert_true(animation.state == Glyph.AnimationState.FINISHED);
        animation.play();
        assert_cmpfloat(animation.value, CompareOperator.EQ, 0);
        assert_true(animation.state == Glyph.AnimationState.PLAYING);
        animation.reset();
    });

    Test.add_func("/animations/instant", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 1);
        var animation = timed(terminal.frame_clock, 0, new Log());
        var done = false;
        animation.done.connect(() => done = true);
        animation.play();
        run_for(30);
        assert_true(done);
        assert_cmpfloat(animation.value, CompareOperator.EQ, 10);
    });

    Test.add_func("/animations/replay-from-handler", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 1);
        var replayed = false;
        var animation = new Glyph.TimedAnimation(terminal.frame_clock, 0, 10, 20);
        animation.notify["value"].connect(() => {
            if (animation.value < 10 || replayed) return;
            replayed = true;
            animation.play();
        });
        var done = 0;
        animation.done.connect(() => done++);

        // played again from the handler of its last value, it is not finished yet
        animation.play();
        while (!replayed) MainContext.default().iteration(true);
        assert_true(animation.state == Glyph.AnimationState.PLAYING);
        assert_cmpint(done, CompareOperator.EQ, 0);

        run_for(200);
        assert_true(animation.state == Glyph.AnimationState.FINISHED);
        assert_cmpint(done, CompareOperator.EQ, 1);
    });
}
