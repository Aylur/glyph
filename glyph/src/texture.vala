/**
 * The pixels of an [class@Image]. Immutable.
 *
 * Pixels take four bytes each: red, green, blue and alpha, not premultiplied.
 */
public class Glyph.Texture : Object {
    public Bytes pixels { get; construct; }

    /**
     * Width in pixels.
     */
    public int width { get; construct; }

    /**
     * Height in pixels.
     */
    public int height { get; construct; }

    /**
     * The number of bytes from the start of a row to the start of the next, 0
     * when there is nothing between rows.
     */
    public int rowstride { get; construct; }

    public Texture(Bytes pixels, int width, int height, int rowstride = 0) {
        Object(pixels: pixels, width: width, height: height, rowstride: rowstride);
    }

    construct {
        if (rowstride == 0) rowstride = width * 4;

        var needed = (int64)rowstride * (height - 1) + (int64)width * 4;
        if (
            width <= 0 ||
            height <= 0 ||
            rowstride < width * 4 ||
            pixels == null ||
            pixels.length < needed
        ) {
            critical("Texture: not enough pixels for %dx%d", width, height);
            width = height = 0;
        }
    }

    // the pixels without anything between rows
    internal uint8[] packed() {
        unowned uint8[] data = pixels.get_data();
        var row = width * 4;
        if (rowstride == row) return data[0:row * height];

        var packed = new uint8[row * height];
        for (int y = 0; y < height; y++) {
            Memory.copy(&packed[y * row], &data[y * rowstride], row);
        }
        return packed;
    }

    // scaled to `columns` by `rows` pixels, each the average of the ones it covers; null for
    // those that are mostly transparent
    internal RgbColor?[] scale(int columns, int rows) {
        unowned uint8[] data = pixels.get_data();
        var scaled = new RgbColor?[columns * rows];
        for (int row = 0; row < rows; row++) {
            var y0 = (int)((int64)row * height / rows);
            var y1 = int.max(y0 + 1, (int)((int64)(row + 1) * height / rows));
            for (int column = 0; column < columns; column++) {
                var x0 = (int)((int64)column * width / columns);
                var x1 = int.max(x0 + 1, (int)((int64)(column + 1) * width / columns));

                uint64 r = 0, g = 0, b = 0, a = 0;
                for (int y = y0; y < y1; y++) {
                    for (int x = x0; x < x1; x++) {
                        var i = y * rowstride + x * 4;
                        var alpha = data[i + 3];
                        r += data[i] * alpha;
                        g += data[i + 1] * alpha;
                        b += data[i + 2] * alpha;
                        a += alpha;
                    }
                }
                var count = (uint64)(x1 - x0) * (y1 - y0);
                if (a * 2 < count * 255) continue;
                scaled[row * columns + column] = new RgbColor(
                    (uint8)(r / a),
                    (uint8)(g / a),
                    (uint8)(b / a)
                );
            }
        }
        return scaled;
    }
}
