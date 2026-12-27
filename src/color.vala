/**
 * A terminal color. Immutable; null where a color is accepted means the terminal's default.
 */
public abstract class Glyph.Color : Object {
    public abstract bool equal(Color other);

    [GIR (visible=false)]
    internal abstract string sgr(bool background);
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

    internal override string sgr(bool background) {
        return "%d;2;%u;%u;%u".printf(background ? 48 : 38, red, green, blue);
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

    internal override string sgr(bool background) {
        return "%d;5;%u".printf(background ? 48 : 38, index);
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
