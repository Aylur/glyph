[Flags]
public enum Glyph.Attributes {
    NONE = 0,
    BOLD,
    DIM,
    ITALIC,
    BLINK,
    REVERSE,
    STRIKETHROUGH,
}

/**
 * How text is underlined. Terminals without the styled underline extension
 * draw every style as a single underline.
 */
public enum Glyph.Underline {
    NONE,
    SINGLE,
    DOUBLE,
    CURLY,
    DOTTED,
    DASHED,
}

/**
 * Colors and attributes of a cell. Immutable; null where a style is accepted
 * means the terminal's default colors without attributes.
 */
public class Glyph.Style : Object {
    public Color? fg { get; construct; }
    public Color? bg { get; construct; }
    public Attributes attributes { get; construct; }
    public Underline underline { get; construct; default = Underline.NONE; }

    /**
     * The color of the underline, null for the color of the text.
     */
    public Color? underline_color { get; construct; }

    public Style(
        Color? fg = null,
        Color? bg = null,
        Attributes attributes = Attributes.NONE,
        Underline underline = Underline.NONE,
        Color? underline_color = null
    ) {
        Object(
            fg: fg,
            bg: bg,
            attributes: attributes,
            underline: underline,
            underline_color: underline_color
        );
    }

    internal static bool same(Style? a, Style? b) {
        if (a == b) return true;
        var attrs_a = a?.attributes ?? Attributes.NONE;
        var attrs_b = b?.attributes ?? Attributes.NONE;
        var underline_a = a?.underline ?? Underline.NONE;
        var underline_b = b?.underline ?? Underline.NONE;
        return (
            attrs_a == attrs_b &&
            underline_a == underline_b &&
            colors_equal(a?.fg, b?.fg) &&
            colors_equal(a?.bg, b?.bg) &&
            colors_equal(a?.underline_color, b?.underline_color)
        );
    }

    private static bool colors_equal(Color? a, Color? b) {
        if (a == b) return true;
        if (a == null || b == null) return false;
        return a.equal(b);
    }

    // `Color.sgr` returns null for subclasses created through introspection, which cannot implement it
    // `base_code` is 38 for the text, 48 for the background and 58 for the underline
    private static string color_sgr(Color? color, int base_code, Terminal terminal) {
        return color?.sgr(base_code, terminal) ?? "%d".printf(base_code + 1);
    }

    internal static string sgr(Style? style, Terminal terminal) {
        var attributes = style?.attributes ?? Attributes.NONE;
        var sb = new StringBuilder("\x1b[0");
        if (Attributes.BOLD in attributes) sb.append(";1");
        if (Attributes.DIM in attributes) sb.append(";2");
        if (Attributes.ITALIC in attributes) sb.append(";3");
        if (Attributes.BLINK in attributes) sb.append(";5");
        if (Attributes.REVERSE in attributes) sb.append(";7");
        if (Attributes.STRIKETHROUGH in attributes) sb.append(";9");
        switch (style?.underline ?? Underline.NONE) {
            case Underline.SINGLE:
                sb.append(";4");
                break;
            case Underline.DOUBLE:
                sb.append(";4:2");
                break;
            case Underline.CURLY:
                sb.append(";4:3");
                break;
            case Underline.DOTTED:
                sb.append(";4:4");
                break;
            case Underline.DASHED:
                sb.append(";4:5");
                break;
            default:
                break;
        }
        sb.append_c(';');
        sb.append(color_sgr(style?.fg, 38, terminal));
        sb.append_c(';');
        sb.append(color_sgr(style?.bg, 48, terminal));
        // an image's placement is not a color to leave out
        var written =
            terminal.color_profile != ColorProfile.NO_COLOR || style?.underline_color is ImageColor;
        if (style?.underline_color != null && written) {
            sb.append_c(';');
            sb.append(color_sgr(style.underline_color, 58, terminal));
        }
        sb.append_c('m');
        return sb.str;
    }
}
