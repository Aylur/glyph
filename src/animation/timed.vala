/**
 * Goes from [property@TimedAnimation:value-from] to
 * [property@TimedAnimation:value-to] in [property@TimedAnimation:duration]
 * milliseconds, following [property@TimedAnimation:easing].
 */
public class Glyph.TimedAnimation : Animation {
    /**
     * How long the animation takes in milliseconds.
     */
    public uint duration { get; set; default = 250; }
    public double value_from { get; set; }
    public double value_to { get; set; }

    /**
     * How the value progresses over time, ease out when null.
     */
    public CubicBezier? easing { get; set; }

    public TimedAnimation(
        FrameClock clock,
        double value_from,
        double value_to,
        uint duration,
        AnimationTarget? target = null
    ) {
        Object(
            clock: clock,
            value_from: value_from,
            value_to: value_to,
            duration: duration,
            target: target
        );
    }

    construct {
        if (easing == null) easing = new CubicBezier.ease_out();
    }

    protected override uint estimate_duration() {
        return duration;
    }

    protected override double calculate_value(uint t) {
        var progress = duration == 0 ? 1.0 : (double)t / duration;
        var eased = (easing ?? new CubicBezier.ease_out()).transform(progress);
        return value_from + (value_to - value_from) * eased;
    }
}
