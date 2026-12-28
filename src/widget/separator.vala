/**
 * A line between other widgets.
 */
public class Glyph.Separator : Widget {
    /**
     * The direction of the line.
     */
    public Orientation orientation { get; set; }

    /**
     * The characters repeated along the line, null for `─` or `│` depending on
     * [property@Separator:orientation].
     */
    public string? grapheme { get; set; }

    public Style? style { get; set; }

    public Separator(Orientation orientation = Orientation.HORIZONTAL) {
        Object(orientation: orientation);
    }

    construct {
        notify["orientation"].connect(() => queue_resize());
        notify["grapheme"].connect(() => queue_resize());
        notify["style"].connect(() => queue_draw());
    }

    private string line() {
        return grapheme ?? (orientation == Orientation.HORIZONTAL ? "─" : "│");
    }

    private int line_width() {
        return widest_cluster(line(), get_terminal()?.grapheme_clusters ?? false);
    }

    protected override void measure_content(
        Orientation measured,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = measured == Orientation.HORIZONTAL ? line_width() : 1;
    }

    protected override void snapshot(Canvas canvas) {
        if (orientation == Orientation.HORIZONTAL) {
            canvas.fill(0, 0, canvas.width, 1, line(), style);
        } else {
            canvas.repeat(orientation, 0, 0, line_width(), canvas.height, line(), style);
        }
    }
}
