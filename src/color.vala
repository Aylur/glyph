/**
 * How many colors a terminal can show. Colors are converted to the nearest
 * one the profile has when drawn.
 */
public enum Glyph.ColorProfile {
    /**
     * No colors, only attributes such as bold, for example when `NO_COLOR` is set.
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
 * A terminal color. Immutable; null where a color is accepted means the terminal's default.
 */
public abstract class Glyph.Color : Object {
    public abstract bool equal(Color other);

    // the terminal decides how the color is written: its color profile, background and palette
    [GIR (visible=false)]
    internal abstract string sgr(bool background, Terminal terminal);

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

    internal static string index_sgr(int index, bool background, Terminal terminal) {
        switch (terminal.color_profile) {
            case ColorProfile.NO_COLOR:
                return background ? "49" : "39";
            case ColorProfile.ANSI:
                if (index >= 16) {
                    int r, g, b;
                    palette_rgb(index, out r, out g, out b);
                    index = nearest_16(r, g, b, terminal);
                }
                var base_code = background ? 40 : 30;
                return "%d".printf(index < 8 ? base_code + index : base_code + 60 + index - 8);
            default:
                return "%d;5;%d".printf(background ? 48 : 38, index);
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
     * An RGB color from a 0xRRGGBB value.
     */
    public RgbColor.hex(uint hex) {
        Object(
            red: (uint8)((hex >> 16) & 0xff),
            green: (uint8)((hex >> 8) & 0xff),
            blue: (uint8)(hex & 0xff)
        );
    }

    /**
     * Linear interpolation towards `other`: 0 returns this color, 1 returns `other`.
     * `amount` is clamped to that range.
     */
    public RgbColor mix(RgbColor other, double amount) {
        var t = amount.clamp(0, 1);
        return new RgbColor(
            mix_channel(red, other.red, t),
            mix_channel(green, other.green, t),
            mix_channel(blue, other.blue, t)
        );
    }

    private static uint8 mix_channel(uint8 from, uint8 to, double t) {
        return (uint8)Math.round(from + ((int)to - (int)from) * t);
    }

    public override bool equal(Color other) {
        var rgb = other as RgbColor;
        return rgb != null && rgb.red == red && rgb.green == green && rgb.blue == blue;
    }

    internal override string sgr(bool background, Terminal terminal) {
        switch (terminal.color_profile) {
            case ColorProfile.TRUE_COLOR:
                return "%d;2;%u;%u;%u".printf(background ? 48 : 38, red, green, blue);
            case ColorProfile.ANSI256:
                return index_sgr(nearest_256(red, green, blue), background, terminal);
            case ColorProfile.ANSI:
                return index_sgr(nearest_16(red, green, blue, terminal), background, terminal);
            default:
                return background ? "49" : "39";
        }
    }
}

/**
 * A slot of the terminal's 256 color palette. Unlike [class@RgbColor] the actual
 * color depends on the terminal, indices 0-15 usually follow the user's theme.
 */
public class Glyph.PaletteColor : Color {
    public uint8 index { get; construct; }

    public PaletteColor(uint8 index) {
        Object(index: index);
    }

    public PaletteColor.ansi(AnsiColor color) {
        Object(index: (uint8)color);
    }

    public override bool equal(Color other) {
        var palette = other as PaletteColor;
        return palette != null && palette.index == index;
    }

    internal override string sgr(bool background, Terminal terminal) {
        return index_sgr(index, background, terminal);
    }
}

/**
 * A color that depends on whether the terminal has a light or a dark
 * background, see [property@Terminal:dark-background].
 */
public class Glyph.AdaptiveColor : Color {
    public Color light { get; construct; }
    public Color dark { get; construct; }

    public AdaptiveColor(Color light, Color dark) {
        Object(light: light, dark: dark);
    }

    public override bool equal(Color other) {
        var adaptive = other as AdaptiveColor;
        return adaptive != null && adaptive.light.equal(light) && adaptive.dark.equal(dark);
    }

    internal override string sgr(bool background, Terminal terminal) {
        var color = terminal.dark_background ? dark : light;
        return color?.sgr(background, terminal) ?? (background ? "49" : "39");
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
