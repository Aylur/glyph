[Flags]
public enum Glyph.Attributes {
    NONE = 0,
    BOLD,
    DIM,
    ITALIC,
    UNDERLINE,
    BLINK,
    REVERSE,
    STRIKETHROUGH,
}

/**
 * Colors and attributes of a cell. Immutable; null where a style is accepted
 * means the terminal's default colors without attributes.
 */
public class Glyph.Style : Object {
    public Color? fg { get; construct; }
    public Color? bg { get; construct; }
    public Attributes attributes { get; construct; }

    public Style(Color? fg = null, Color? bg = null, Attributes attributes = Attributes.NONE) {
        Object(fg: fg, bg: bg, attributes: attributes);
    }

    public bool equal(Style other) {
        return same(this, other);
    }

    internal static bool same(Style? a, Style? b) {
        if (a == b) return true;
        var attrs_a = a?.attributes ?? Attributes.NONE;
        var attrs_b = b?.attributes ?? Attributes.NONE;
        return (attrs_a == attrs_b && colors_equal(a?.fg, b?.fg) && colors_equal(a?.bg, b?.bg));
    }

    private static bool colors_equal(Color? a, Color? b) {
        if (a == b) return true;
        if (a == null || b == null) return false;
        return a.equal(b);
    }

    // `Color.sgr` returns null for subclasses created through introspection, which cannot implement it
    private static string color_sgr(
        Color? color,
        bool background,
        ColorProfile profile,
        bool dark
    ) {
        return color?.sgr(background, profile, dark) ?? (background ? "49" : "39");
    }

    internal static string sgr(Style? style, ColorProfile profile, bool dark) {
        var attributes = style?.attributes ?? Attributes.NONE;
        var sb = new StringBuilder("\x1b[0");
        if (Attributes.BOLD in attributes) sb.append(";1");
        if (Attributes.DIM in attributes) sb.append(";2");
        if (Attributes.ITALIC in attributes) sb.append(";3");
        if (Attributes.UNDERLINE in attributes) sb.append(";4");
        if (Attributes.BLINK in attributes) sb.append(";5");
        if (Attributes.REVERSE in attributes) sb.append(";7");
        if (Attributes.STRIKETHROUGH in attributes) sb.append(";9");
        sb.append_c(';');
        sb.append(color_sgr(style?.fg, false, profile, dark));
        sb.append_c(';');
        sb.append(color_sgr(style?.bg, true, profile, dark));
        sb.append_c('m');
        return sb.str;
    }
}
