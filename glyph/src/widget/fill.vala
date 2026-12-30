/**
 * The filled part of a [class@Track]. What it covers depends on the number of
 * thumbs:
 *
 *  - none: from the lowest value to the value of the [class@Meter]
 *  - one: from the lowest value to the [class@Thumb]
 *  - several: between neighboring thumbs, the first fill between the first two and so on
 *
 * It covers whole cells, unless the track has no thumbs and both
 * [property@Fill:grapheme] and [property@Track:grapheme] have their default value.
 * Then it ends in a partial block such as `▌`, with a precision of an eighth of a
 * cell.
 */
public class Glyph.Fill : Widget {
    internal const string FULL = "█";

    private const string[] LEFT_BLOCKS = { "▏", "▎", "▍", "▌", "▋", "▊", "▉" };
    private const string[] LOWER_BLOCKS = { "▁", "▂", "▃", "▄", "▅", "▆", "▇" };

    private Orientation orientation;
    private bool mirrored = false;
    // cells between the start of the track and the fill
    private int offset = 0;
    private int track_length = 0;
    // how much of the last cell is filled, 0 for all of it
    private int eighths = 0;

    /**
     * The characters repeated along the fill, each one cell wide. They are aligned to
     * the start of the track, so they stay in place when the value changes.
     */
    public string grapheme { get; set; default = FULL; }

    public Style? style { get; set; }

    /**
     * Return the style of a cell, or null for [property@Fill:style]. `cell` counts from
     * the lowest value of the track. `length` is the length of the whole track in cells.
     *
     * Emitted while drawing, so handlers must not change widgets. Call
     * [method@Widget.queue_draw] when the styles depend on anything other than
     * properties of the fill or its range and that changes.
     */
    public signal Style? style_cell(int cell, int length);

    construct {
        // whether it ends in a partial block is part of the layout
        notify["grapheme"].connect(() => queue_resize());
        notify["style"].connect(() => queue_draw());
    }

    internal void place(
        Orientation orientation,
        bool mirrored,
        int offset,
        int track_length,
        int eighths
    ) {
        this.orientation = orientation;
        this.mirrored = mirrored;
        this.offset = offset;
        this.track_length = track_length;
        this.eighths = eighths;
    }

    protected override void measure_content(
        Orientation measured,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 1;
    }

    protected override void draw_content(Canvas canvas) {
        var horizontal = orientation == HORIZONTAL;
        var length = horizontal ? canvas.width : canvas.height;
        var clusters = split_graphemes(grapheme);
        if (clusters.length == 0) return;

        for (int i = 0; i < length; i++) {
            var track_cell = mirrored ? track_length - 1 - offset - i : offset + i;
            // below 0 in a container other than a track, which does not place it
            var index = (track_cell % clusters.length + clusters.length) % clusters.length;
            var cell_grapheme = clusters[index];
            var cell_style = style_cell(offset + i, track_length) ?? style;
            if (eighths > 0 && i == length - 1) {
                cell_grapheme = horizontal ? LEFT_BLOCKS[eighths - 1] : LOWER_BLOCKS[eighths - 1];
                // the uncovered part belongs to the track, whose background is already there
                cell_style = with_background(cell_style, null);
            } else if (grapheme == FULL && cell_style?.bg == null) {
                // text laid over the fill keeps the background of its cells
                cell_style = with_background(cell_style, cell_style?.fg);
            }

            var cell = mirrored ? length - 1 - i : i;
            if (horizontal) {
                canvas.fill(cell, 0, 1, canvas.height, cell_grapheme, cell_style);
            } else {
                canvas.fill(0, cell, canvas.width, 1, cell_grapheme, cell_style);
            }
        }
    }

    private static Style? with_background(Style? style, Color? background) {
        if (style == null) return null;
        return new Style(style.fg, background, style.attributes);
    }
}
