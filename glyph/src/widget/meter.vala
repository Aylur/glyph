/**
 * Shows a value, such as the progress of a task, as the length of the [class@Fill]
 * in its [class@Track].
 */
public class Glyph.Meter : Range {
    /**
     * The value to show. It is drawn clamped to [property@Range:min-value] and
     * [property@Range:max-value].
     */
    public double value { get; set; }

    public Meter(double value = 0) {
        Object(value: value);
    }

    construct {
        notify["value"].connect(() => queue_resize());
    }
}
