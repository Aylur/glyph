/**
 * A line between other widgets.
 */
public class Glyph.Separator : Widget {
    /**
     * The direction of the line.
     */
    public Orientation orientation { get; set; }

    /**
     * The grapheme cluster the line is drawn with, null for `─` or `│`
     * depending on [property@Separator:orientation].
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

    protected override void measure_content(
        Orientation measured,
        int for_size,
        out int minimum,
        out int natural
    ) {
        var terminal = get_terminal();
        var graphemes = terminal != null && terminal.grapheme_clusters;
        minimum =
            natural = measured == Orientation.HORIZONTAL ? cluster_width(line(), graphemes) : 1;
    }

    protected override void snapshot(Canvas canvas) {
        if (orientation == Orientation.HORIZONTAL) {
            canvas.fill(0, 0, canvas.width, 1, line(), style);
        } else {
            for (int y = 0; y < canvas.height; y++) canvas.set_cell(0, y, line(), style);
        }
    }
}
