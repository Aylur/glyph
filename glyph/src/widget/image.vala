/**
 * Shows a [class@Texture] as large as fits, keeping its aspect ratio. It asks
 * for the size of the texture, or less where there is not enough space.
 *
 * Terminals with [property@Terminal:kitty-graphics] show the actual pixels,
 * others two pixels per cell as colored half blocks.
 */
public class Glyph.Image : Widget {
    // half blocks for the size they were last drawn at
    private RgbColor?[]? scaled;
    private int scaled_columns = 0;
    private int scaled_rows = 0;

    public Texture? texture { get; set; }

    public Image(Texture? texture = null) {
        Object(texture: texture);
    }

    construct {
        notify["texture"].connect(() => {
            scaled = null;
            queue_resize();
        });
    }

    private bool is_empty() {
        return texture == null || texture.width == 0;
    }

    // how many columns wide the texture is for each row of its height
    private double ratio() {
        double cell_width, cell_height;
        cell_size(out cell_width, out cell_height);
        return texture.width / cell_width / (texture.height / cell_height);
    }

    private void cell_size(out double width, out double height) {
        var terminal = get_terminal();
        width = terminal?.cell_width ?? Terminal.DEFAULT_CELL_WIDTH;
        height = terminal?.cell_height ?? Terminal.DEFAULT_CELL_HEIGHT;
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
        if (is_empty()) return;

        double cell_width, cell_height;
        cell_size(out cell_width, out cell_height);
        var columns = int.max(1, (int)Math.ceil(texture.width / cell_width));
        var rows = int.max(1, (int)Math.ceil(texture.height / cell_height));

        minimum = 1;
        if (orientation == Orientation.HORIZONTAL) {
            natural = for_size < 0 || for_size >= rows
                ? columns
                : int.max(1, (int)Math.round(for_size * ratio()));
        } else {
            natural = for_size < 0 || for_size >= columns
                ? rows
                : int.max(1, (int)Math.round(for_size / ratio()));
        }
    }

    protected override void snapshot(Canvas canvas) {
        var terminal = get_terminal();
        if (is_empty() || terminal == null || canvas.width == 0 || canvas.height == 0) return;

        var columns = int.min(canvas.width, Graphics.MAX_CELLS);
        var rows = int.max(1, (int)Math.round(columns / ratio()));
        var most_rows = int.min(canvas.height, Graphics.MAX_CELLS);
        if (rows > most_rows) {
            rows = most_rows;
            columns = ((int)Math.round(rows * ratio())).clamp(1, columns);
        }
        var area = canvas.sub(
            (canvas.width - columns) / 2,
            (canvas.height - rows) / 2,
            columns,
            rows
        );

        // what is printed may be shown after the image is gone, or somewhere else
        if (terminal.kitty_graphics && !is_printing()) {
            var style = terminal.graphics.place(texture, columns, rows);
            for (int y = 0; y < rows; y++) {
                for (int x = 0; x < columns; x++) {
                    area.set_cell(x, y, Graphics.placeholder(x, y), style);
                }
            }
        } else {
            draw_blocks(area, columns, rows);
        }
    }

    private void draw_blocks(Canvas canvas, int columns, int rows) {
        if (scaled == null || scaled_columns != columns || scaled_rows != rows) {
            scaled = texture.scale(columns, rows * 2);
            scaled_columns = columns;
            scaled_rows = rows;
        }

        for (int y = 0; y < rows; y++) {
            for (int x = 0; x < columns; x++) {
                var top = scaled[2 * y * columns + x];
                var bottom = scaled[(2 * y + 1) * columns + x];
                if (top != null) {
                    canvas.set_cell(x, y, "▀", new Style(top, bottom));
                } else if (bottom != null) {
                    canvas.set_cell(x, y, "▄", new Style(bottom));
                }
            }
        }
    }
}
