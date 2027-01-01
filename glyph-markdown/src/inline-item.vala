[Flags]
public enum GlyphMarkdown.InlineFlags {
    NONE = 0,
    BOLD,
    ITALIC,
    STRIKETHROUGH,
    CODE,

    /**
     * The text is the description of an image, or its URL when it has none.
     */
    IMAGE,
}

/**
 * A piece of text that looks the same throughout. Nested markup is flattened:
 * `**a *b***` is a bold item followed by a bold and italic one.
 */
public class GlyphMarkdown.InlineItem : Object {
    public string content { get; internal set; default = ""; }
    public InlineFlags flags { get; internal set; }

    /**
     * The URL the text links to, null for no link.
     */
    public string? link { get; internal set; }

    /**
     * The URL of the image, null when the item is not an image.
     */
    public string? source { get; internal set; }

    internal InlineItem() {}

    /**
     * Creates the span shown without an [callback@InlineFactory]:
     *
     *  - bold, italic and strikethrough text has that attribute
     *  - code is cyan
     *  - links are blue and underlined
     *  - images are magenta and link to the image
     */
    public Glyph.Span create_default() {
        Glyph.Attributes attributes = NONE;
        if (BOLD in flags) attributes |= BOLD;
        if (ITALIC in flags) attributes |= ITALIC;
        if (STRIKETHROUGH in flags) attributes |= STRIKETHROUGH;

        Glyph.Color? color = null;
        if (IMAGE in flags) {
            color = new Glyph.PaletteColor.ansi(MAGENTA);
        } else if (CODE in flags) {
            color = new Glyph.PaletteColor.ansi(CYAN);
        } else if (link != null) {
            color = new Glyph.PaletteColor.ansi(BLUE);
        }

        Glyph.Style? style = null;
        if (color != null || attributes != NONE) {
            Glyph.Underline underline = link != null
                ? Glyph.Underline.SINGLE
                : Glyph.Underline.NONE;
            style = new Glyph.Style(color, null, attributes, underline);
        }
        return new Glyph.Span(content, style) { link = link ?? source };
    }
}
