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

    public Separator(Orientation orientation = HORIZONTAL) {
        Object(orientation: orientation);
    }

    construct {
        notify["orientation"].connect(() => queue_resize());
        notify["grapheme"].connect(() => queue_resize());
        notify["style"].connect(() => queue_draw());
    }

    private string line() {
        return grapheme ?? (orientation == HORIZONTAL ? "─" : "│");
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
        minimum = natural = measured == HORIZONTAL ? line_width() : 1;
    }

    protected override void draw_content(Canvas canvas) {
        if (orientation == HORIZONTAL) {
            canvas.fill(0, 0, canvas.width, 1, line(), style);
        } else {
            canvas.repeat(orientation, 0, 0, line_width(), canvas.height, line(), style);
        }
    }
}
