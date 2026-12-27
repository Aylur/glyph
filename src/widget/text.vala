/**
 * A single line of text.
 */
// TODO: wrapping, ellipsizing, alignment and spans
public class Glyph.Text : Widget {
    public string content { get; set; default = ""; }
    public Style? style { get; set; }

    public Text(string content = "") {
        Object(content: content);
    }

    construct {
        notify["content"].connect(() => queue_resize());
        notify["style"].connect(() => queue_draw());
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        if (orientation == Orientation.HORIZONTAL) {
            minimum = 0;
            natural = display_width(content);
        } else {
            minimum = natural = 1;
        }
    }

    protected override void snapshot(Canvas canvas) {
        canvas.print(0, 0, content, style);
    }
}
