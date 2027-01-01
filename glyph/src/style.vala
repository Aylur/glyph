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
 * How text is underlined. Terminals without styled underlines draw a single
 * underline instead.
 */
public enum Glyph.Underline {
    NONE,
    SINGLE,
    DOUBLE,
    CURLY,
    DOTTED,
    DASHED,
}

public errordomain Glyph.StyleError {
    /**
     * The text is not a valid style.
     */
    PARSE,
}

/**
 * Colors and attributes of a cell. Immutable. Null where a style is accepted means
 * the terminal's default colors without attributes.
 */
public class Glyph.Style : Object {
    public Color? fg { get; construct; }
    public Color? bg { get; construct; }
    public Attributes attributes { get; construct; }
    public Underline underline { get; construct; default = NONE; }

    /**
     * The color of the underline, null for the color of the text.
     */
    public Color? underline_color { get; construct; }

    public Style(
        Color? fg = null,
        Color? bg = null,
        Attributes attributes = NONE,
        Underline underline = NONE,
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

    /**
     * Parses a style such as `bold underline:curly fg:blue bg:#1e1e2e`. Words are
     * separated by spaces and can be in any order. When two set the same thing the last
     * one wins.
     *
     * Words:
     *
     *  - `bold`
     *  - `dim`
     *  - `italic`
     *  - `blink`
     *  - `reverse`
     *  - `strikethrough`
     *  - `underline`: a single underline
     *  - `underline:` followed by `none`, `single`, `double`, `curly`, `dotted` or `dashed`
     *  - `underline-color:` followed by a color
     *  - `fg:` followed by a color
     *  - `bg:` followed by a color
     *
     * Colors:
     *
     *  - `#rrggbb` or `#rgb`
     *  - the name of an [enum@AnsiColor], such as `bright-black`
     *  - `0` to `255`: an index of the terminal's palette
     *  - `fg` or `bg`: the terminal's [class@DefaultColor]
     *  - `gradient(45, blue, #ff8800)`: a [class@GradientColor] from its angle and colors
     *  - `mix(blue, #ff8800, 0.3)`: a [class@MixColor] from two colors and the amount, `0` to `1`
     *
     * Mix a color with `bg` to make it look translucent, such as `fg:mix(blue, bg, 0.3)`.
     */
    public static Style parse(string text) throws StyleError {
        Color? fg = null;
        Color? bg = null;
        Color? underline_color = null;
        Attributes attributes = NONE;
        Underline underline = NONE;

        foreach (var word in Color.split(text, ' ')) {
            if (word == "") continue;
            var parts = word.split(":", 2);
            if (parts.length == 1) {
                if (word == "underline") {
                    underline = SINGLE;
                    continue;
                }
                unowned var attribute = attributes_class().get_value_by_nick(word);
                // some versions of GLib ignore the case
                if (attribute?.value_nick != word || attribute.value == 0)
                    throw new StyleError.PARSE("\"%s\" is not an attribute", word);
                attributes |= (Attributes)attribute.value;
                continue;
            }
            switch (parts[0]) {
                case "fg":
                    fg = Color.parse(parts[1]);
                    break;
                case "bg":
                    bg = Color.parse(parts[1]);
                    break;
                case "underline-color":
                    underline_color = Color.parse(parts[1]);
                    break;
                case "underline":
                    unowned var kind = underline_class().get_value_by_nick(parts[1]);
                    if (kind?.value_nick != parts[1])
                        throw new StyleError.PARSE("\"%s\" is not an underline", parts[1]);
                    underline = (Underline)kind.value;
                    break;
                default:
                    throw new StyleError.PARSE("\"%s\" is not part of a style", word);
            }
        }
        return new Style(fg, bg, attributes, underline, underline_color);
    }

    /**
     * This style with what it leaves unset taken from `below`. Attributes of both apply.
     */
    public Style over(Style? below) {
        if (below == null) return this;
        return new Style(
            fg ?? below.fg,
            bg ?? below.bg,
            attributes | below.attributes,
            underline != NONE ? underline : below.underline,
            underline_color ?? below.underline_color
        );
    }

    /**
     * The style as text that [func@Style.parse] accepts.
     */
    public string to_string() {
        var sb = new StringBuilder();
        foreach (unowned var attribute in attributes_class().values) {
            if (attribute.value != 0 && (Attributes)attribute.value in attributes)
                add_word(sb, attribute.value_nick);
        }
        if (underline == SINGLE) {
            add_word(sb, "underline");
        } else if (underline != NONE) {
            add_word(sb, "underline:" + underline_class().get_value(underline).value_nick);
        }
        add_color(sb, "underline-color:", underline_color);
        add_color(sb, "fg:", fg);
        add_color(sb, "bg:", bg);
        return sb.str;
    }

    private static void add_word(StringBuilder sb, string word) {
        if (sb.len > 0) sb.append_c(' ');
        sb.append(word);
    }

    private static void add_color(StringBuilder sb, string key, Color? color) {
        var text = color?.serialize();
        if (text != null) add_word(sb, key + text);
    }

    private static FlagsClass attributes_class() {
        return (FlagsClass)typeof(Attributes).class_ref();
    }

    private static EnumClass underline_class() {
        return (EnumClass)typeof(Underline).class_ref();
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
        if (BOLD in attributes) sb.append(";1");
        if (DIM in attributes) sb.append(";2");
        if (ITALIC in attributes) sb.append(";3");
        if (BLINK in attributes) sb.append(";5");
        if (REVERSE in attributes) sb.append(";7");
        if (STRIKETHROUGH in attributes) sb.append(";9");
        switch (style?.underline ?? Underline.NONE) {
            case SINGLE:
                sb.append(";4");
                break;
            case DOUBLE:
                sb.append(";4:2");
                break;
            case CURLY:
                sb.append(";4:3");
                break;
            case DOTTED:
                sb.append(";4:4");
                break;
            case DASHED:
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
        var written = terminal.color_profile != NO_COLOR || style?.underline_color is ImageColor;
        if (style?.underline_color != null && written) {
            sb.append_c(';');
            sb.append(color_sgr(style.underline_color, 58, terminal));
        }
        sb.append_c('m');
        return sb.str;
    }
}
