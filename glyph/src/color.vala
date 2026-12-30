/**
 * The colors a terminal can show. Other colors are drawn as the nearest one in the
 * profile.
 */
public enum Glyph.ColorProfile {
    /**
     * No colors, only attributes such as bold.
     */
    NO_COLOR,

    /**
     * The 16 colors of the terminal's theme.
     */
    ANSI,

    /**
     * The 256 color palette.
     */
    ANSI256,

    /**
     * 24-bit RGB colors.
     */
    TRUE_COLOR,
}

/**
 * A terminal color. Immutable. Null where a color is accepted means the terminal's
 * default.
 *
 *  - [class@RgbColor]: a 24-bit color
 *  - [class@PaletteColor]: a color of the terminal's palette
 *  - [class@DefaultColor]: the terminal's default background or text color
 *  - [class@GradientColor]: a gradient through several colors
 *  - [class@MixColor]: a mix of two colors
 */
public abstract class Glyph.Color : Object {
    [GIR (visible=false)]
    internal abstract bool equal(Color other);

    // `base_code` is 38 for the text, 48 for the background and 58 for the underline; the
    // terminal decides how the color is written: its color profile and palette
    [GIR (visible=false)]
    internal abstract string sgr(int base_code, Terminal terminal);

    // null when it is not known how the color looks
    [GIR (visible=false)]
    internal virtual RgbColor? to_rgb(Terminal? terminal) {
        return null;
    }

    // the color of the cell at `x`, `y` of an area of the given size
    [GIR (visible=false)]
    internal virtual Color? at(int x, int y, int width, int height, Terminal? terminal) {
        return this;
    }

    // null for colors that cannot be written as text
    [GIR (visible=false)]
    internal virtual string? serialize() {
        return null;
    }

    // only one of the two when it is not known how the other looks
    internal static Color? blend(Color? from, Color? to, double amount, Terminal? terminal) {
        var start = from?.to_rgb(terminal);
        var end = to?.to_rgb(terminal);
        if (start != null && end != null) return start.mix(end, amount);
        return end != null ? to : from;
    }

    internal static Color parse(string text) throws StyleError {
        if (text == "bg") return new DefaultColor.background();
        if (text == "fg") return new DefaultColor.foreground();
        if (text.has_prefix("#")) return parse_hex(text);
        if (text.has_prefix("gradient(") && text.has_suffix(")"))
            return parse_gradient(text.slice("gradient(".length, -1));
        if (text.has_prefix("mix(") && text.has_suffix(")"))
            return parse_mix(text.slice("mix(".length, -1));
        if (Regex.match_simple("^[0-9]{1,3}$", text) && int.parse(text) <= 255)
            return new PaletteColor((uint8)int.parse(text));

        unowned var name = ansi_class().get_value_by_nick(text);
        // some versions of GLib ignore the case
        if (name?.value_nick != text)
            throw new StyleError.PARSE("\"%s\" is not a color", text);
        return new PaletteColor((uint8)name.value);
    }

    private static Color parse_hex(string text) throws StyleError {
        if (!Regex.match_simple("^#([0-9a-fA-F]{3}){1,2}$", text))
            throw new StyleError.PARSE("\"%s\" is not a color", text);
        var hex = (uint)uint64.parse(text.substring(1), 16);
        if (text.length == 7) return new RgbColor.hex(hex);
        return new RgbColor(
            (uint8)((hex >> 8) * 0x11),
            (uint8)((hex >> 4 & 0xf) * 0x11),
            (uint8)((hex & 0xf) * 0x11)
        );
    }

    private static Color parse_gradient(string text) throws StyleError {
        var parts = split(text, ',');
        double angle;
        var valid = double.try_parse(parts[0], out angle) && angle.is_finite();
        // an empty string is parsed as 0
        if (!valid || parts[0] == "")
            throw new StyleError.PARSE("\"%s\" is not the angle of a gradient", parts[0]);
        Color[] colors = {};
        foreach (var part in parts[1:]) colors += parse(part);
        return new GradientColor(colors, angle);
    }

    private static Color parse_mix(string text) throws StyleError {
        var parts = split(text, ',');
        if (parts.length != 3)
            throw new StyleError.PARSE("\"%s\" is not two colors and an amount", text);
        double amount;
        var valid = double.try_parse(parts[2], out amount) && amount >= 0 && amount <= 1;
        // an empty string is parsed as 0
        if (!valid || parts[2] == "")
            throw new StyleError.PARSE("\"%s\" is not an amount from 0 to 1", parts[2]);
        return new MixColor(parse(parts[0]), parse(parts[1]), amount);
    }

    // `double.to_string` writes 0.3 as 0.29999999999999999
    internal static string number(double value) {
        var buffer = new char[double.DTOSTR_BUF_SIZE];
        var text = value.format(buffer, "%.15g");
        return double.parse(text) == value ? text : value.to_string();
    }

    internal static EnumClass ansi_class() {
        return (EnumClass)typeof(AnsiColor).class_ref();
    }

    // the parts of `text` without the space around them, leaving what is in parentheses
    // together; a space as the `separator` stands for any whitespace
    internal static string[] split(string text, char separator) {
        string[] parts = {};
        var start = 0;
        var depth = 0;
        for (int i = 0; i < text.length; i++) {
            var c = text[i];
            if (c == '(') depth++;
            if (c == ')') depth--;
            if (depth > 0 || (c != separator && !(separator == ' ' && c.isspace()))) continue;
            parts += text.slice(start, i).strip();
            start = i + 1;
        }
        parts += text.substring(start).strip();
        return parts;
    }

    // xterm's default colors for the first 16 palette slots, used to pick the nearest
    // one since the actual colors depend on the user's theme
    private const uint32[] ANSI_RGB = {
        0x000000,
        0xcd0000,
        0x00cd00,
        0xcdcd00,
        0x0000ee,
        0xcd00cd,
        0x00cdcd,
        0xe5e5e5,
        0x7f7f7f,
        0xff0000,
        0x00ff00,
        0xffff00,
        0x5c5cff,
        0xff00ff,
        0x00ffff,
        0xffffff,
    };

    private const int[] CUBE_LEVELS = { 0, 95, 135, 175, 215, 255 };

    internal static void palette_rgb(int index, out int r, out int g, out int b) {
        if (index < 16) {
            r = (int)(ANSI_RGB[index] >> 16) & 0xff;
            g = (int)(ANSI_RGB[index] >> 8) & 0xff;
            b = (int)ANSI_RGB[index] & 0xff;
        } else if (index < 232) {
            var cube = index - 16;
            r = CUBE_LEVELS[cube / 36];
            g = CUBE_LEVELS[(cube / 6) % 6];
            b = CUBE_LEVELS[cube % 6];
        } else {
            r = g = b = 8 + (index - 232) * 10;
        }
    }

    private static int distance(int r1, int g1, int b1, int r2, int g2, int b2) {
        return (r1 - r2) * (r1 - r2) + (g1 - g2) * (g1 - g2) + (b1 - b2) * (b1 - b2);
    }

    private static int nearest_level(int value) {
        var best = 0;
        for (int i = 1; i < CUBE_LEVELS.length; i++) {
            if ((value - CUBE_LEVELS[i]).abs() < (value - CUBE_LEVELS[best]).abs()) best = i;
        }
        return best;
    }

    // the nearest slot of the color cube or the gray ramp, leaving out the themed first 16
    internal static int nearest_256(int r, int g, int b) {
        var cube = 16 + nearest_level(r) * 36 + nearest_level(g) * 6 + nearest_level(b);
        var gray = 232 + (((r + g + b) / 3 - 8 + 5) / 10).clamp(0, 23);

        int cr, cg, cb, gr, gg, gb;
        palette_rgb(cube, out cr, out cg, out cb);
        palette_rgb(gray, out gr, out gg, out gb);
        return distance(r, g, b, gr, gg, gb) < distance(r, g, b, cr, cg, cb) ? gray : cube;
    }

    // reported theme colors are used where known, xterm's defaults elsewhere
    internal static int nearest_16(int r, int g, int b, Terminal terminal) {
        var best = 0;
        var best_distance = int.MAX;
        for (int i = 0; i < 16; i++) {
            int pr, pg, pb;
            var reported = terminal.get_palette_color(i);
            if (reported != null) {
                pr = reported.red;
                pg = reported.green;
                pb = reported.blue;
            } else {
                palette_rgb(i, out pr, out pg, out pb);
            }
            var d = distance(r, g, b, pr, pg, pb);
            if (d < best_distance) {
                best = i;
                best_distance = d;
            }
        }
        return best;
    }

    internal static string index_sgr(int index, int base_code, Terminal terminal) {
        switch (terminal.color_profile) {
            case NO_COLOR:
                return "%d".printf(base_code + 1);
            case ANSI:
                if (index >= 16) {
                    int r, g, b;
                    palette_rgb(index, out r, out g, out b);
                    index = nearest_16(r, g, b, terminal);
                }
                // underlines have no 16 color codes of their own
                if (base_code == 58)
                    return "58;5;%d".printf(index);
                var first = base_code == 48 ? 40 : 30;
                return "%d".printf(index < 8 ? first + index : first + 60 + index - 8);
            default:
                return "%d;5;%d".printf(base_code, index);
        }
    }
}

public class Glyph.RgbColor : Color {
    public uint8 red { get; construct; }
    public uint8 green { get; construct; }
    public uint8 blue { get; construct; }

    public RgbColor(uint8 red, uint8 green, uint8 blue) {
        Object(red: red, green: green, blue: blue);
    }

    /**
     * An RGB color from a `0xRRGGBB` value.
     */
    public RgbColor.hex(uint hex) {
        Object(
            red: (uint8)((hex >> 16) & 0xff),
            green: (uint8)((hex >> 8) & 0xff),
            blue: (uint8)(hex & 0xff)
        );
    }

    // in the OKLab color space, where even steps look even
    internal RgbColor mix(RgbColor other, double amount) {
        var t = amount.clamp(0, 1);
        double l1, a1, b1, l2, a2, b2;
        to_oklab(out l1, out a1, out b1);
        other.to_oklab(out l2, out a2, out b2);
        return from_oklab(l1 + (l2 - l1) * t, a1 + (a2 - a1) * t, b1 + (b2 - b1) * t);
    }

    // the constants are from https://bottosson.github.io/posts/oklab/
    private void to_oklab(out double l, out double a, out double b) {
        var red = to_linear(this.red);
        var green = to_linear(this.green);
        var blue = to_linear(this.blue);

        var lms_l = Math.cbrt(0.4122214708 * red + 0.5363325363 * green + 0.0514459929 * blue);
        var lms_m = Math.cbrt(0.2119034982 * red + 0.6806995451 * green + 0.1073969566 * blue);
        var lms_s = Math.cbrt(0.0883024619 * red + 0.2817188376 * green + 0.6299787005 * blue);

        l = 0.2104542553 * lms_l + 0.7936177850 * lms_m - 0.0040720468 * lms_s;
        a = 1.9779984951 * lms_l - 2.4285922050 * lms_m + 0.4505937099 * lms_s;
        b = 0.0259040371 * lms_l + 0.7827717662 * lms_m - 0.8086757660 * lms_s;
    }

    private static RgbColor from_oklab(double l, double a, double b) {
        var lms_l = Math.pow(l + 0.3963377774 * a + 0.2158037573 * b, 3);
        var lms_m = Math.pow(l - 0.1055613458 * a - 0.0638541728 * b, 3);
        var lms_s = Math.pow(l - 0.0894841775 * a - 1.2914855480 * b, 3);

        return new RgbColor(
            from_linear(4.0767416621 * lms_l - 3.3077115913 * lms_m + 0.2309699292 * lms_s),
            from_linear(-1.2684380046 * lms_l + 2.6097574011 * lms_m - 0.3413193965 * lms_s),
            from_linear(-0.0041960863 * lms_l - 0.7034186147 * lms_m + 1.7076147010 * lms_s)
        );
    }

    // channels are stored with the sRGB gamma curve, but light adds up without it
    private static double to_linear(uint8 channel) {
        var value = channel / 255.0;
        return value <= 0.04045 ? value / 12.92 : Math.pow((value + 0.055) / 1.055, 2.4);
    }

    // clamped, since not every OKLab color can be shown in sRGB
    private static uint8 from_linear(double light) {
        var value = light <= 0.0031308 ? light * 12.92 : 1.055 * Math.pow(light, 1 / 2.4) - 0.055;
        return (uint8)Math.round(value.clamp(0, 1) * 255);
    }

    internal override bool equal(Color other) {
        var rgb = other as RgbColor;
        return rgb != null && rgb.red == red && rgb.green == green && rgb.blue == blue;
    }

    internal override string? serialize() {
        return "#%02x%02x%02x".printf(red, green, blue);
    }

    internal override RgbColor? to_rgb(Terminal? terminal) {
        return this;
    }

    internal override string sgr(int base_code, Terminal terminal) {
        switch (terminal.color_profile) {
            case TRUE_COLOR:
                return "%d;2;%u;%u;%u".printf(base_code, red, green, blue);
            case ANSI256:
                return index_sgr(nearest_256(red, green, blue), base_code, terminal);
            case ANSI:
                return index_sgr(nearest_16(red, green, blue, terminal), base_code, terminal);
            default:
                return "%d".printf(base_code + 1);
        }
    }
}

/**
 * A color of the terminal's 256 color palette. Indices 0 to 15 usually follow the
 * user's theme, see [enum@AnsiColor].
 */
public class Glyph.PaletteColor : Color {
    public uint8 index { get; construct; }

    public PaletteColor(uint8 index) {
        Object(index: index);
    }

    public PaletteColor.ansi(AnsiColor color) {
        Object(index: (uint8)color);
    }

    internal override bool equal(Color other) {
        var palette = other as PaletteColor;
        return palette != null && palette.index == index;
    }

    internal override string? serialize() {
        unowned var name = ansi_class().get_value(index);
        return name != null ? name.value_nick : index.to_string();
    }

    internal override RgbColor? to_rgb(Terminal? terminal) {
        var reported = terminal?.get_palette_color(index);
        if (reported != null) return reported;

        int r, g, b;
        palette_rgb(index, out r, out g, out b);
        return new RgbColor((uint8)r, (uint8)g, (uint8)b);
    }

    internal override string sgr(int base_code, Terminal terminal) {
        return index_sgr(index, base_code, terminal);
    }
}

/**
 * The default background or text color of the terminal, for use in a
 * [class@MixColor] or [class@GradientColor]. Mixing it into a color makes that
 * color look translucent.
 *
 * Until the terminal reports the color, a mix shows only its other color.
 */
public class Glyph.DefaultColor : Color {
    private bool is_background;

    /**
     * See [property@Terminal:background-color].
     */
    public DefaultColor.background() {
        is_background = true;
    }

    /**
     * See [property@Terminal:foreground-color].
     */
    public DefaultColor.foreground() {
        is_background = false;
    }

    internal override bool equal(Color other) {
        var color = other as DefaultColor;
        return color != null && color.is_background == is_background;
    }

    internal override string? serialize() {
        return is_background ? "bg" : "fg";
    }

    internal override RgbColor? to_rgb(Terminal? terminal) {
        return is_background ? terminal?.background_color : terminal?.foreground_color;
    }

    internal override string sgr(int base_code, Terminal terminal) {
        var default_code = "%d".printf(base_code + 1);
        // the terminal's own default may be more than a color, such as a transparent background
        if (base_code == (is_background ? 48 : 38)) return default_code;
        return to_rgb(terminal)?.sgr(base_code, terminal) ?? default_code;
    }
}

/**
 * A linear gradient at any angle.
 *
 * It spans the whole [class@Canvas] it is drawn on: the content box of a widget, or
 * its border box for a [class@Border].
 */
public class Glyph.GradientColor : Color {
    private const double EPSILON = 1e-6;

    private Color[] colors = {};

    /**
     * The direction in degrees, counterclockwise:
     *
     *  - 0: left to right
     *  - 45: bottom left to top right
     *  - 90: bottom to top
     */
    public double angle { get; construct; }

    /**
     * A gradient through evenly spaced `colors`. Palette colors use the values the
     * terminal reported.
     */
    public GradientColor(Color[] colors, double angle = 0) {
        Object(angle: angle);
        this.colors = colors;
    }

    internal override Color? at(int x, int y, int width, int height, Terminal? terminal) {
        if (colors.length == 0) return null;

        // in pixels, since cells are taller than wide and angles would look off
        var cell_width = terminal?.cell_width ?? Terminal.DEFAULT_CELL_WIDTH;
        var cell_height = terminal?.cell_height ?? Terminal.DEFAULT_CELL_HEIGHT;
        var across = Math.cos(angle * Math.PI / 180) * cell_width;
        var up = Math.sin(angle * Math.PI / 180) * cell_height;

        // between the corners furthest apart in that direction, which get the first and last color
        var length = (width - 1) * across.abs() + (height - 1) * up.abs();
        var distance = (x - (width - 1) / 2.0) * across - (y - (height - 1) / 2.0) * up;
        var amount = length > EPSILON ? (distance / length + 0.5).clamp(0, 1) : 0;

        var position = amount * (colors.length - 1);
        // sines and cosines are not exact
        if ((position - Math.round(position)).abs() < EPSILON)
            position = Math.round(position);
        var index = (int)position;
        // drawn as it is where nothing is mixed in, so that theme colors stay the terminal's own
        if (position == index)
            return colors[index].at(0, 0, 1, 1, terminal);

        return blend(
            colors[index].at(0, 0, 1, 1, terminal),
            colors[index + 1].at(0, 0, 1, 1, terminal),
            position - index,
            terminal
        );
    }

    internal override string? serialize() {
        var sb = new StringBuilder("gradient(");
        sb.append(number(angle));
        foreach (var color in colors) {
            var text = color.serialize();
            if (text == null) return null;
            sb.append(", ");
            sb.append(text);
        }
        sb.append_c(')');
        return sb.str;
    }

    internal override RgbColor? to_rgb(Terminal? terminal) {
        return colors.length > 0 ? colors[0].to_rgb(terminal) : null;
    }

    internal override bool equal(Color other) {
        var gradient = other as GradientColor;
        if (gradient == null || gradient.angle != angle || gradient.colors.length != colors.length)
            return false;

        for (int i = 0; i < colors.length; i++) {
            if (!colors[i].equal(gradient.colors[i])) return false;
        }
        return true;
    }

    // canvases draw the color of each cell instead
    internal override string sgr(int base_code, Terminal terminal) {
        return to_rgb(terminal)?.sgr(base_code, terminal) ?? "%d".printf(base_code + 1);
    }
}

/**
 * A color between two others, mixed in the perceptually uniform OKLab color space.
 * Palette colors use the values the terminal reported.
 */
public class Glyph.MixColor : Color {
    private double _amount;

    public Color from { get; construct; }
    public Color to { get; construct; }

    /**
     * How far to mix, clamped to the range from 0 for [property@MixColor:from] to 1 for
     * [property@MixColor:to].
     */
    public double amount {
        get { return _amount; }
        construct { _amount = value.clamp(0, 1); }
    }

    public MixColor(Color from, Color to, double amount) {
        Object(from: from, to: to, amount: amount);
    }

    internal override Color? at(int x, int y, int width, int height, Terminal? terminal) {
        // drawn as it is where nothing is mixed in, so that theme colors stay the terminal's own
        if (amount == 0) return from.at(x, y, width, height, terminal);
        if (amount == 1) return to.at(x, y, width, height, terminal);

        return blend(
            from.at(x, y, width, height, terminal),
            to.at(x, y, width, height, terminal),
            amount,
            terminal
        );
    }

    internal override string? serialize() {
        var start = from.serialize();
        var end = to.serialize();
        if (start == null || end == null) return null;
        return "mix(%s, %s, %s)".printf(start, end, number(amount));
    }

    internal override RgbColor? to_rgb(Terminal? terminal) {
        return at(0, 0, 1, 1, terminal)?.to_rgb(terminal);
    }

    internal override bool equal(Color other) {
        var mix = other as MixColor;
        return (
            mix != null &&
            mix.amount == amount &&
            mix.from.equal(from) &&
            mix.to.equal(to)
        );
    }

    // canvases draw the color of each cell instead
    internal override string sgr(int base_code, Terminal terminal) {
        return at(0, 0, 1, 1, terminal)?.sgr(base_code, terminal) ?? "%d".printf(base_code + 1);
    }
}

public enum Glyph.AnsiColor {
    BLACK,
    RED,
    GREEN,
    YELLOW,
    BLUE,
    MAGENTA,
    CYAN,
    WHITE,
    BRIGHT_BLACK,
    BRIGHT_RED,
    BRIGHT_GREEN,
    BRIGHT_YELLOW,
    BRIGHT_BLUE,
    BRIGHT_MAGENTA,
    BRIGHT_CYAN,
    BRIGHT_WHITE,
}
