/**
 * Shows a value, such as the progress of a task or a level, by how far the
 * [class@Fill] of its [class@Track] reaches.
 */
public class Glyph.Meter : Range {
    /**
     * Shown clamped to [property@Range:min-value] and [property@Range:max-value].
     */
    public double value { get; set; }

    public Meter(double value = 0) {
        Object(value: value);
    }

    construct {
        notify["value"].connect(() => queue_resize());
    }
}
