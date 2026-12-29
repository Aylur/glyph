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
 * Text made of [class@Span]s, each in its own style, split into lines at line
 * breaks. Lines wider than the widget are cut off unless [property@Text:wrap]
 * or [property@Text:ellipsize] is set.
 */
public class Glyph.Text : Widget {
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
        insert(spans.length > 0 ? spans[spans.length - 1] : null, span);
    }

    /**
     * Inserts `span` after `after`, or first when `after` is null. A span that
     * is part of another text is removed from it.
     */
    public void insert(Span? after, Span span) {
        if (span == after) return;
        if (after != null && after.parent != this) {
            critical("insert: `after` is not a span of this text");
            return;
        }

        // the old text may hold the only reference
        var keep_alive = span;
        if (span.parent == this) {
            spans.remove(span);
        } else {
            span.parent?.remove(span);
            span.notify.connect(on_span_changed);
        }

        uint index = 0;
        if (after != null) {
            index = spans.length - 1;
            // looking it up would make appending many spans slow
            if (spans[index] != after)
                spans.find(after, out index);
        }
        spans.insert(after == null ? 0 : (int)index + 1, keep_alive);
        keep_alive.set_parent(this);
        invalidate();
    }

    public void remove(Span span) {
        if (span.parent != this) return;

        // the array may hold the only reference, so the span is detached first
        span.notify.disconnect(on_span_changed);
        span.set_parent(null);
        // looking it up would make removing many spans slow
        if (spans[spans.length - 1] == span) {
            spans.remove_index(spans.length - 1);
        } else {
            spans.remove(span);
        }
        invalidate();
    }

    public Span[] get_spans() {
        return spans.data;
    }

    private void on_span_changed(Object span, ParamSpec pspec) {
        if (pspec.name == "content" || pspec.name == "style") {
            invalidate();
        } else if (pspec.name == "link") {
            queue_draw();
        }
    }

    private void invalidate() {
        text_layout = null;
        laid_out = null;
        queue_resize();
    }

    private TextLayout get_layout() {
        var terminal = get_terminal();
        var graphemes = terminal != null && terminal.grapheme_clusters;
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
        var block_width = block_width(text_lines, canvas.width);

        for (int y = 0; y < text_lines.length; y++) {
            var line = text_lines[y];
            var columns = place(line, block_width);
            for (int i = 0; i < line.clusters.length; i++) {
                var run = line.runs[i];
                var link = run >= 0 && run < spans.length ? spans[run].link : null;
                canvas.set_linked_cell(columns[i], y, line.clusters[i], line.styles[i], link);
            }
        }
    }

    /**
     * The span drawn at `x`, `y`, relative to the border box of this text, or
     * null when there is no text at that point.
     */
    internal Span? get_span_at(int x, int y) {
        int content_x, content_y, content_width, content_height;
        content_box(out content_x, out content_y, out content_width, out content_height);
        x -= content_x;
        y -= content_y;

        var text_lines = lay_out(content_width);
        if (x < 0 || y < 0 || x >= content_width || y >= text_lines.length) return null;

        var line = text_lines[y];
        var columns = place(line, block_width(text_lines, content_width));
        for (int i = 0; i < line.clusters.length; i++) {
            if (x >= columns[i] && x < columns[i] + line.widths[i]) {
                var run = line.runs[i];
                return run >= 0 && run < spans.length ? spans[run] : null;
            }
        }
        return null;
    }

    public override EventTarget? pick_target(int x, int y) {
        if (!contains(x, y)) return null;

        var span = get_span_at(x, y);
        if (span != null) return span;
        return this;
    }

    // the width lines are justified within
    private int block_width(TextLine[] text_lines, int width) {
        if (justify == Justification.FILL || justify == Justification.FILL_LAST_LINE) return width;

        var longest = 0;
        foreach (var line in text_lines) longest = int.max(longest, line.width);
        return int.min(longest, width);
    }

    // The column of each cluster of `line`. Filling spreads the extra cells over the
    // spaces between words, the leftmost gaps taking the remainder.
    private int[] place(TextLine line, int block_width) {
        var extra = int.max(0, block_width - line.width);
        var x = 0;
        var stretch = 0;
        switch (justify) {
            case Justification.CENTER:
                x = extra / 2;
                break;
            case Justification.RIGHT:
                x = extra;
                break;
            case Justification.FILL:
            case Justification.FILL_LAST_LINE:
                if (justify == Justification.FILL_LAST_LINE || !line.ends_paragraph)
                    stretch = extra;
                break;
            default:
                break;
        }

        var gaps = 0;
        if (stretch > 0) {
            for (int i = 1; i < line.clusters.length; i++) {
                if (line.clusters[i] == " " && line.clusters[i - 1] != " ") gaps++;
            }
        }

        var columns = new int[line.clusters.length];
        var gap = 0;
        for (int i = 0; i < line.clusters.length; i++) {
            columns[i] = x;
            x += line.widths[i];
            if (gaps > 0 && line.clusters[i] == " " && i > 0 && line.clusters[i - 1] != " ") {
                x += stretch / gaps + (gap < stretch % gaps ? 1 : 0);
                gap++;
            }
        }
        return columns;
    }

    public override void dispose() {
        while (spans.length > 0) remove(spans[0]);
        base.dispose();
    }
}
