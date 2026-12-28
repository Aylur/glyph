/**
 * A translated and clipped view into the screen buffer, handed to
 * [vfunc@Widget.snapshot]. Coordinates are relative to the widget's content box.
 */
public class Glyph.Canvas : Object {
    private Buffer buffer;
    private int origin_x;
    private int origin_y;
    private int clip_x;
    private int clip_y;
    private int clip_width;
    private int clip_height;

    public int width { get; private set; }
    public int height { get; private set; }

    internal Canvas(Buffer buffer) {
        this.buffer = buffer;
        width = clip_width = buffer.width;
        height = clip_height = buffer.height;
    }

    /**
     * A canvas for the given sub-rectangle, clipped to this canvas.
     */
    public Canvas sub(int x, int y, int width, int height) {
        var canvas = new Canvas(buffer);
        canvas.origin_x = origin_x + x;
        canvas.origin_y = origin_y + y;
        canvas.width = int.max(0, width);
        canvas.height = int.max(0, height);

        var x0 = int.max(clip_x, canvas.origin_x);
        var y0 = int.max(clip_y, canvas.origin_y);
        var x1 = int.min(clip_x + clip_width, canvas.origin_x + canvas.width);
        var y1 = int.min(clip_y + clip_height, canvas.origin_y + canvas.height);
        canvas.clip_x = x0;
        canvas.clip_y = y0;
        canvas.clip_width = int.max(0, x1 - x0);
        canvas.clip_height = int.max(0, y1 - y0);
        return canvas;
    }

    // whether nothing drawn on it shows
    internal bool is_clipped() {
        return clip_width == 0 || clip_height == 0;
    }

    private bool visible(int abs_x, int abs_y, int cell_width) {
        return (
            abs_x >= clip_x &&
            abs_y >= clip_y &&
            abs_x + cell_width <= clip_x + clip_width &&
            abs_y < clip_y + clip_height
        );
    }

    /**
     * Draws a single grapheme cluster.
     */
    public void set_cell(int x, int y, string grapheme, Style? style = null) {
        put(x, y, grapheme, cluster_width(grapheme, buffer.graphemes), style);
    }

    // a cell that is part of the hyperlink to `link`
    internal void set_linked_cell(int x, int y, string grapheme, Style? style, string? link) {
        put(x, y, grapheme, cluster_width(grapheme, buffer.graphemes), style, link);
    }

    private void put(int x, int y, string grapheme, int width, Style? style, string? link = null) {
        // clusters without width, such as a lone zero width joiner (U+200D), have no cell to go into
        if (width == 0)
            return;

        var abs_x = origin_x + x;
        var abs_y = origin_y + y;
        if (visible(abs_x, abs_y, width)) {
            var cell_style = over(abs_x, abs_y, without_gradients(x, y, style));
            buffer.set(abs_x, abs_y, grapheme, width, cell_style, link);
        }
    }

    // `style` with the colors its gradients have at `x`, `y`
    private Style? without_gradients(int x, int y, Style? style) {
        if (
            !(style?.fg is GradientColor) &&
            !(style?.bg is GradientColor) &&
            !(style?.underline_color is GradientColor)
        )
            return style;

        return new Style(
            color_at(x, y, style.fg),
            color_at(x, y, style.bg),
            style.attributes,
            style.underline,
            color_at(x, y, style.underline_color)
        );
    }

    private Color? color_at(int x, int y, Color? color) {
        var gradient = color as GradientColor;
        return gradient != null ? gradient.at(x, y, width, height, buffer.terminal) : color;
    }

    // `style` with the background already drawn at the cell when it has none
    private Style? over(int abs_x, int abs_y, Style? style) {
        var below = buffer.cells[abs_y * buffer.width + abs_x].style?.bg;
        if (below == null || style?.bg != null) return style;
        if (style == null) return new Style(null, below);
        return new Style(style.fg, below, style.attributes, style.underline, style.underline_color);
    }

    /**
     * Draws a single line of text and returns the number of cells it advanced.
     */
    public int print(int x, int y, string text, Style? style = null) {
        int advance = 0;
        foreach (var cluster in split_graphemes(text)) {
            var width = cluster_width(cluster, buffer.graphemes);
            put(x + advance, y, cluster, width, style);
            advance += width;
        }
        return advance;
    }

    /**
     * Number of cells `text` takes on this canvas.
     */
    public int measure(string text) {
        return text_width(text, buffer.graphemes);
    }

    /**
     * Repeats the characters of `pattern` across each row.
     */
    public void fill(
        int x,
        int y,
        int width,
        int height,
        string pattern = " ",
        Style? style = null
    ) {
        repeat(Orientation.HORIZONTAL, x, y, width, height, pattern, style);
    }

    // with a vertical `orientation` the pattern runs down each column instead
    internal void repeat(
        Orientation orientation,
        int x,
        int y,
        int width,
        int height,
        string pattern,
        Style? style
    ) {
        var clusters = split_graphemes(pattern);
        if (clusters.length == 0) return;

        var widths = new int[clusters.length];
        for (int i = 0; i < clusters.length; i++) {
            widths[i] = int.max(1, cluster_width(clusters[i], buffer.graphemes));
        }

        for (int row = 0; row < height; row++) {
            var i = orientation == Orientation.VERTICAL ? row % clusters.length : 0;
            for (int col = 0; col + widths[i] <= width;) {
                set_cell(x + col, y + row, clusters[i], style);
                col += widths[i];
                if (orientation == Orientation.HORIZONTAL) i = (i + 1) % clusters.length;
            }
        }
    }

    public void draw_border(Border? border) {
        if (border == null) return;

        var left = border.thickness(Sides.LEFT);
        var right = border.thickness(Sides.RIGHT);
        var top = border.thickness(Sides.TOP);
        var bottom = border.thickness(Sides.BOTTOM);
        if (width < left + right || height < top + bottom) return;

        var style = border.style;
        var x = width - 1;
        var y = height - 1;

        if (top > 0) fill(left, 0, width - left - right, 1, border.top, style);
        if (bottom > 0) fill(left, y, width - left - right, 1, border.bottom, style);
        if (left > 0)
            repeat(Orientation.VERTICAL, 0, top, 1, height - top - bottom, border.left, style);
        if (right > 0)
            repeat(Orientation.VERTICAL, x, top, 1, height - top - bottom, border.right, style);

        if (top > 0 && left > 0) set_cell(0, 0, border.top_left ?? " ", style);
        if (top > 0 && right > 0) set_cell(x, 0, border.top_right ?? " ", style);
        if (bottom > 0 && left > 0) set_cell(0, y, border.bottom_left ?? " ", style);
        if (bottom > 0 && right > 0) set_cell(x, y, border.bottom_right ?? " ", style);
    }
}
