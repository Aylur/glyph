/**
 * A bar filled in proportion to a value, such as the progress of a task or a
 * level. Horizontal meters fill from the left and vertical ones from the bottom.
 *
 * With the default [property@Meter:fill] and [property@Meter:track] the bar
 * ends in a partial block such as `▌`, showing eighths of a cell. Other
 * characters fill whole cells.
 */
public class Glyph.Meter : Widget {
    private const string FULL = "█";
    private const string BLANK = " ";
    private const int NATURAL_LENGTH = 20;

    private const string[] LEFT_BLOCKS = { "▏", "▎", "▍", "▌", "▋", "▊", "▉" };
    private const string[] LOWER_BLOCKS = { "▁", "▂", "▃", "▄", "▅", "▆", "▇" };

    public Orientation orientation { get; set; }

    /**
     * Shown clamped to [property@Meter:min-value] and [property@Meter:max-value].
     */
    public double value { get; set; }
    public double min_value { get; set; default = 0; }
    public double max_value { get; set; default = 1.0; }

    /**
     * The character of the filled part, one cell wide.
     */
    public string fill { get; set; default = FULL; }

    /**
     * The character of the rest of the bar, one cell wide.
     */
    public string track { get; set; default = BLANK; }

    /**
     * The style of the filled part.
     */
    public Style? style { get; set; }

    /**
     * The style of the rest of the bar.
     */
    public Style? track_style { get; set; }

    /**
     * Asks for the style of a filled cell, null for [property@Meter:style].
     * `cell` counts from the start of the bar, which is `length` cells long
     * including the part that is not filled.
     *
     * Emitted while drawing, so handlers must not change widgets. Call
     * [method@Widget.queue_draw] when the styles change for another reason
     * than a property of the meter.
     */
    public signal Style? style_cell(int cell, int length);

    public Meter(double value = 0) {
        Object(value: value);
    }

    construct {
        notify.connect((pspec) => {
            switch (pspec.name) {
                case "orientation":
                    queue_resize();
                    break;
                case "value":
                case "min-value":
                case "max-value":
                case "fill":
                case "track":
                case "style":
                case "track-style":
                    queue_draw();
                    break;
            }
        });
    }

    private double fraction() {
        var range = max_value - min_value;
        var fraction = range > 0 ? (value - min_value) / range : 0;
        // also false for NaN
        return fraction > 0 ? double.min(fraction, 1) : 0;
    }

    protected override void measure_content(
        Orientation measured,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = 1;
        natural = measured == orientation ? NATURAL_LENGTH : 1;
    }

    protected override void snapshot(Canvas canvas) {
        var horizontal = orientation == Orientation.HORIZONTAL;
        var length = horizontal ? canvas.width : canvas.height;

        var steps = fill == FULL && track == BLANK ? 8 : 1;
        var filled = (int)Math.round(fraction() * length * steps);
        var cells = filled / steps;
        var rest = filled % steps;

        canvas.fill(0, 0, canvas.width, canvas.height, track, track_style);
        for (int i = 0; i < cells; i++) {
            var cell_style = style_cell(i, length) ?? style;
            // text laid over the bar keeps the background of its cells
            if (fill == FULL && cell_style?.bg == null)
                cell_style = with_background(cell_style, cell_style?.fg);
            draw_cell(canvas, i, fill, cell_style);
        }
        if (rest == 0) return;

        // the uncovered part of a partial block shows its background, which belongs to the track
        draw_cell(
            canvas,
            cells,
            horizontal ? LEFT_BLOCKS[rest - 1] : LOWER_BLOCKS[rest - 1],
            with_background(style_cell(cells, length) ?? style, track_style?.bg)
        );
    }

    private void draw_cell(Canvas canvas, int cell, string grapheme, Style? style) {
        if (orientation == Orientation.HORIZONTAL) {
            canvas.fill(cell, 0, 1, canvas.height, grapheme, style);
        } else {
            canvas.fill(0, canvas.height - 1 - cell, canvas.width, 1, grapheme, style);
        }
    }

    private static Style? with_background(Style? style, Color? background) {
        if (style == null && background == null) return null;
        return new Style(style?.fg, background, style?.attributes ?? Attributes.NONE);
    }
}
