/**
 * A piece of text with its own style inside a [class@Text]. Spans are only
 * drawn as part of their Text.
 */
public class Glyph.Span : Widget {
    public string content { get; set; default = ""; }

    /**
     * The style of the span, null to use the style of the [class@Text].
     */
    public Style? style { get; set; }

    public Span(string content = "", Style? style = null) {
        Object(content: content, style: style);
    }
}
