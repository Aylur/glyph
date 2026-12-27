/**
 * A piece of text with its own style inside a [class@Text].
 */
public class Glyph.Span : Object {
    internal unowned Text? _parent;

    public string content { get; set; default = ""; }

    /**
     * The style of the span, null to use the style of the [class@Text].
     */
    public Style? style { get; set; }

    /**
     * The text this span is part of.
     */
    public Text? parent {
        get { return _parent; }
    }

    public Span(string content = "", Style? style = null) {
        Object(content: content, style: style);
    }
}
