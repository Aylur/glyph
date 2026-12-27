public enum Glyph.Justification {
    LEFT,
    CENTER,
    RIGHT,
    FILL,
    /**
     * Like [enum@Glyph.Justification.FILL], but also stretch the last line of each paragraph.
     */
    FILL_LAST_LINE,
}

/**
 * Text made of [class@Span] children, each in its own style, split into lines
 * at line breaks. Lines wider than the widget are cut off unless
 * [property@Text:wrap] or [property@Text:ellipsize] is set.
 */
public class Glyph.Text : Widget, Container {
    private GenericArray<Span> spans = new GenericArray<Span>();
    private TextLayout? text_layout;

    // the last laid out lines and the width they were laid out for
    private TextLine[]? laid_out;
    private int laid_out_width = -2;

    /**
     * The style of spans that do not have one.
     */
    public Style? style { get; set; }

    /**
     * How lines are aligned relative to each other.
     */
    public Justification justify { get; set; default = Justification.LEFT; }

    /**
     * Whether lines wider than the widget continue on the next line. Lines break
     * where Unicode allows it (UAX #14), such as after spaces and hyphens and
     * between CJK characters; words that do not fit on a line of their own
     * break between characters.
     */
    public bool wrap { get; set; }

    /**
     * Where to cut lines wider than the widget, replacing the cut text with an
     * ellipsis. Also marks text cut off by [property@Text:lines].
     */
    public EllipsizeMode ellipsize { get; set; default = EllipsizeMode.NONE; }

    /**
     * The maximum number of lines to show, -1 for no limit.
     */
    public int lines { get; set; default = -1; }

    /**
     * The maximum natural width in cells, -1 for no limit. A wrapping text
     * asks for no more than this, so it wraps there unless it is given more.
     */
    public int max_width_chars { get; set; default = -1; }

    public Text() {
        Object();
    }

    construct {
        notify.connect((pspec) => {
            switch (pspec.name) {
                case "wrap":
                case "ellipsize":
                case "lines":
                case "max-width-chars":
                    invalidate();
                    break;
                case "style":
                case "justify":
                    if (pspec.name == "style") invalidate();
                    queue_draw();
                    break;
            }
        });
    }

    public void append(Span span) {
        insert_child(get_last_child(), span);
    }

    public void prepend(Span span) {
        insert_child(null, span);
    }

    public void remove(Span span) {
        remove_child(span);
    }

    /**
     * Inserts `child` after `after`, or first when `after` is null. Only
     * [class@Span]s are accepted.
     */
    public void insert_child(Widget? after, Widget child) {
        if (!(child is Span)) {
            critical(
                "insert_child: a Text only takes Span children, not %s",
                child.get_type().name()
            );
            return;
        }
        if (child == after) return;
        if (after != null && after.parent != this) {
            critical("insert_child: `after` is not a child of this text");
            return;
        }

        // the old parent may hold the only reference
        var span = (Span)child;
        if (span.parent == this) {
            spans.remove(span);
        } else {
            span.parent?.remove_child(span);
            span.notify.connect(on_span_changed);
        }

        uint index = 0;
        if (after != null) spans.find((Span)after, out index);
        spans.insert(after == null ? 0 : (int)index + 1, span);
        span.parent = this;
        invalidate();
    }

    public void remove_child(Widget child) {
        if (child.parent != this) return;

        // the array may hold the only reference, so the span is detached first
        child.notify.disconnect(on_span_changed);
        child.parent = null;
        spans.remove((Span)child);
        invalidate();
    }

    public Widget? get_first_child() {
        return spans.length > 0 ? spans[0] : null;
    }

    public Widget? get_last_child() {
        return spans.length > 0 ? spans[spans.length - 1] : null;
    }

    private void on_span_changed(Object span, ParamSpec pspec) {
        if (pspec.name == "content" || pspec.name == "style") invalidate();
    }

    private void invalidate() {
        text_layout = null;
        laid_out = null;
        queue_resize();
    }

    private TextLayout get_layout() {
        var root = get_root();
        var graphemes = root != null && root.terminal.grapheme_clusters;
        if (text_layout != null && text_layout.graphemes == graphemes) return text_layout;

        string[] texts = {};
        Style?[] styles = {};
        foreach (var span in spans) {
            texts += span.content;
            styles += span.style ?? style;
        }

        text_layout = new TextLayout(texts, styles, graphemes);
        laid_out = null;
        return text_layout;
    }

    // `width` is -1 when unknown
    private TextLine[] lay_out(int width) {
        var layout = get_layout();
        if (laid_out != null && laid_out_width == width) return laid_out;

        laid_out = layout.layout(width, wrap, lines, ellipsize);
        laid_out_width = width;
        return laid_out;
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        var layout = get_layout();
        if (orientation == Orientation.HORIZONTAL) {
            natural = layout.natural_width;
            if (wrap) {
                minimum = layout.widest_cluster;
            } else if (ellipsize != EllipsizeMode.NONE) {
                minimum = int.min(natural, 1);
            } else {
                minimum = 0;
            }
            if (max_width_chars >= 0) natural = int.max(minimum, int.min(natural, max_width_chars));
        } else {
            minimum = natural = lay_out(for_size).length;
        }
    }

    protected override void snapshot(Canvas canvas) {
        var text_lines = lay_out(canvas.width);
        var fill = justify == Justification.FILL || justify == Justification.FILL_LAST_LINE;

        var longest = 0;
        foreach (var line in text_lines) longest = int.max(longest, line.width);
        var block_width = fill ? canvas.width : int.min(longest, canvas.width);

        for (int y = 0; y < text_lines.length; y++) {
            var line = text_lines[y];
            var extra = int.max(0, block_width - line.width);
            switch (justify) {
                case Justification.CENTER:
                    print_line(canvas, extra / 2, y, line, 0);
                    break;
                case Justification.RIGHT:
                    print_line(canvas, extra, y, line, 0);
                    break;
                case Justification.FILL:
                case Justification.FILL_LAST_LINE:
                    var stretch = justify == Justification.FILL_LAST_LINE || !line.ends_paragraph;
                    print_line(canvas, 0, y, line, stretch ? extra : 0);
                    break;
                default:
                    print_line(canvas, 0, y, line, 0);
                    break;
            }
        }
    }

    // `extra` cells are spread over the spaces between words, the leftmost gaps taking the remainder
    private void print_line(Canvas canvas, int x, int y, TextLine line, int extra) {
        var gaps = 0;
        if (extra > 0) {
            for (int i = 1; i < line.clusters.length; i++) {
                if (line.clusters[i] == " " && line.clusters[i - 1] != " ") gaps++;
            }
        }

        var gap = 0;
        for (int i = 0; i < line.clusters.length; i++) {
            canvas.set_cell(x, y, line.clusters[i], line.styles[i]);
            x += line.widths[i];
            if (gaps > 0 && line.clusters[i] == " " && i > 0 && line.clusters[i - 1] != " ") {
                x += extra / gaps + (gap < extra % gaps ? 1 : 0);
                gap++;
            }
        }
    }

    public override void dispose() {
        while (spans.length > 0) remove_child(spans[0]);
        base.dispose();
    }
}
