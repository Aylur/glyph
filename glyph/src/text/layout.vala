public enum Glyph.EllipsizeMode {
    NONE,
    START,
    MIDDLE,
    END,
}

/**
 * A run of styled grapheme clusters forming one line of laid out text.
 */
internal class Glyph.TextLine {
    public string[] clusters = {};
    public int[] widths = {};
    public Style?[] styles = {};
    // index of the run each cluster comes from, -1 for none
    public int[] runs = {};
    public int width = 0;
    public bool ends_paragraph;

    public void add(string cluster, int cluster_width, Style? style, int run) {
        clusters += cluster;
        widths += cluster_width;
        styles += style;
        runs += run;
        width += cluster_width;
    }
}

/**
 * Splits styled text into grapheme clusters once and lays it out into lines
 * for a given width, breaking lines where UAX #14 allows it.
 */
internal class Glyph.TextLayout {
    private const string ELLIPSIS = "…";

    public bool graphemes { get; private set; }

    private string[] clusters = {};
    private int[] widths = {};
    private Style?[] styles = {};
    private int[] runs = {};
    // whether a line may break after the cluster
    private bool[] breakable = {};
    // paragraphs as cluster ranges, without the clusters ending them
    private int[] paragraph_starts = {};
    private int[] paragraph_ends = {};

    // line ranges collected while laying out
    private int[] line_starts = {};
    private int[] line_ends = {};
    private bool[] line_last = {};

    /**
     * Width of the longest paragraph without wrapping.
     */
    public int natural_width { get; private set; }

    /**
     * Width of the widest grapheme cluster, the narrowest width text can wrap to.
     */
    public int widest_cluster { get; private set; }

    public TextLayout(string[] texts, Style?[] run_styles, bool graphemes) {
        this.graphemes = graphemes;

        var text = string.joinv("", texts);
        var length = text.length;
        if (length == 0) {
            paragraph_starts = { 0 };
            paragraph_ends = { 0 };
            return;
        }

        var line_breaks = new char[length];
        Unibreak.set_linebreaks_utf8(text.data, length, null, line_breaks);

        // byte offset where each run ends, to look up the style of a cluster
        int[] run_ends = {};
        var offset = 0;
        foreach (var run in texts) {
            offset += run.length;
            run_ends += offset;
        }

        var start = 0;
        var paragraph_start = 0;
        var run = 0;
        // column within the paragraph, for tab stops
        var column = 0;
        foreach (var cluster in split_graphemes(text)) {
            var end = start + cluster.length;
            while (run < run_ends.length - 1 && start >= run_ends[run]) run++;

            if (is_newline(cluster)) {
                paragraph_starts += paragraph_start;
                paragraph_ends += clusters.length;
                paragraph_start = clusters.length;
                column = 0;
                start = end;
                continue;
            }

            // a tab becomes the spaces up to the next tab stop, so wrapping treats it like them
            if (cluster == "\t") {
                var spaces = tab_advance(column);
                for (int i = 0; i < spaces; i++) {
                    clusters += " ";
                    widths += 1;
                    styles += run_styles[run];
                    runs += run;
                    breakable +=
                        i == spaces - 1 && line_breaks[end - 1] != Unibreak.LINEBREAK_NOBREAK;
                }
                widest_cluster = int.max(widest_cluster, 1);
                column += spaces;
                start = end;
                continue;
            }

            var cluster_width = cluster_width(cluster, graphemes);
            clusters += cluster;
            widths += cluster_width;
            styles += run_styles[run];
            runs += run;
            breakable += line_breaks[end - 1] != Unibreak.LINEBREAK_NOBREAK;
            widest_cluster = int.max(widest_cluster, cluster_width);
            column += cluster_width;
            start = end;
        }

        paragraph_starts += paragraph_start;
        paragraph_ends += clusters.length;

        for (int i = 0; i < paragraph_starts.length; i++) {
            natural_width = int.max(
                natural_width,
                range_width(paragraph_starts[i], paragraph_ends[i])
            );
        }
    }

    private bool is_space(int index) {
        var c = clusters[index].get_char();
        return c.isspace() && !is_newline(clusters[index]);
    }

    private bool all_spaces(int start, int end) {
        for (int i = start; i < end; i++) {
            if (!is_space(i)) return false;
        }
        return true;
    }

    private int range_width(int start, int end) {
        var width = 0;
        for (int i = start; i < end; i++) width += widths[i];
        return width;
    }

    /**
     * Lays out the text for `width` cells, -1 for unlimited width. At most
     * `max_lines` lines are returned when it is positive; with `ellipsize` the
     * last of them then ends in an ellipsis, and lines wider than `width` are
     * shortened.
     */
    public TextLine[] layout(int width, bool wrap, int max_lines, EllipsizeMode ellipsize) {
        line_starts = {};
        line_ends = {};
        line_last = {};

        for (int p = 0; p < paragraph_starts.length; p++) {
            if (!wrap || width < 0) {
                line_starts += paragraph_starts[p];
                line_ends += paragraph_ends[p];
                line_last += true;
            } else {
                wrap_paragraph(paragraph_starts[p], paragraph_ends[p], int.max(1, width));
            }
        }

        var count = line_starts.length;
        var cut = max_lines > 0 && count > max_lines;
        if (cut) count = max_lines;

        var lines = new TextLine[count];
        for (int i = 0; i < count; i++) {
            var line = new TextLine();
            line.ends_paragraph = line_last[i];
            for (int c = line_starts[i]; c < line_ends[i]; c++)
                line.add(clusters[c], widths[c], styles[c], runs[c]);

            if (width >= 0 && ellipsize != EllipsizeMode.NONE) {
                if (cut && i == count - 1) {
                    line = shorten(line, width, EllipsizeMode.END, true);
                } else if (line.width > width) {
                    line = shorten(line, width, ellipsize, false);
                }
            }
            lines[i] = line;
        }
        return lines;
    }

    private void wrap_paragraph(int start, int end, int width) {
        var line_start = start;
        var line_end = start;
        // width including trailing spaces
        var line_width = 0;

        var word_start = start;
        while (word_start < end) {
            var word_end = next_break(word_start, end);
            // the indentation of a paragraph stays with its first word, on its own it
            // would be a line of nothing but trimmed spaces
            while (word_start == start && word_end < end && all_spaces(word_start, word_end))
                word_end = next_break(word_end, end);

            var word_width = range_width(word_start, word_end);
            var visible_end = word_end;
            while (visible_end > word_start && is_space(visible_end - 1)) visible_end--;
            var word_visible = range_width(word_start, visible_end);

            if (line_end > line_start && line_width + word_visible <= width) {
                line_width += word_width;
                line_end = word_end;
                word_start = word_end;
                continue;
            }

            if (line_end > line_start) {
                push_trimmed(line_start, line_end, false);
            }

            line_start = line_end = word_start;
            line_width = 0;

            if (word_visible > width) {
                // a word too wide for a line of its own breaks between clusters
                for (int c = word_start; c < visible_end; c++) {
                    if (line_end > line_start && line_width + widths[c] > width) {
                        // not trimmed, the only spaces a word ends in here are indentation
                        push(line_start, line_end, false);
                        line_start = c;
                        line_width = 0;
                    }
                    line_width += widths[c];
                    line_end = c + 1;
                }
                line_width += word_width - word_visible;
                line_end = word_end;
            } else {
                line_end = word_end;
                line_width = word_width;
            }
            word_start = word_end;
        }

        push_trimmed(line_start, line_end, true);
    }

    // the end of the word starting at `start`, after the first cluster a line may break after
    private int next_break(int start, int end) {
        var word_end = start;
        while (word_end < end - 1 && !breakable[word_end]) word_end++;
        return word_end + 1;
    }

    // spaces where a line wraps are not drawn
    private void push_trimmed(int start, int end, bool ends_paragraph) {
        while (end > start && is_space(end - 1)) end--;
        push(start, end, ends_paragraph);
    }

    private void push(int start, int end, bool ends_paragraph) {
        line_starts += start;
        line_ends += end;
        line_last += ends_paragraph;
    }

    // the … takes the style and run of the first cluster it replaces
    private static Style? style_of(TextLine line, int index) {
        return index >= 0 && index < line.styles.length ? line.styles[index] : null;
    }

    private static int run_of(TextLine line, int index) {
        return index >= 0 && index < line.runs.length ? line.runs[index] : -1;
    }

    private static TextLine shorten(TextLine line, int width, EllipsizeMode mode, bool force) {
        if (line.width <= width && !force) return line;

        var ellipsis_width = 1;
        var budget = width - ellipsis_width;
        var result = new TextLine();
        result.ends_paragraph = line.ends_paragraph;
        if (budget < 0) return result;

        var n = line.clusters.length;
        switch (mode) {
            case EllipsizeMode.START: {
                var first = n;
                var used = 0;
                while (first > 0 && used + line.widths[first - 1] <= budget)
                    used += line.widths[--first];
                var replaced = first > 0 ? first - 1 : -1;
                result.add(
                    ELLIPSIS,
                    ellipsis_width,
                    style_of(line, replaced),
                    run_of(line, replaced)
                );
                for (int i = first; i < n; i++)
                    result.add(line.clusters[i], line.widths[i], line.styles[i], line.runs[i]);
                break;
            }

            case EllipsizeMode.MIDDLE: {
                var left_budget = budget - budget / 2;
                var right_budget = budget / 2;
                var left = 0;
                var used = 0;
                while (left < n && used + line.widths[left] <= left_budget)
                    used += line.widths[left++];
                var right = n;
                used = 0;
                while (right > left && used + line.widths[right - 1] <= right_budget)
                    used += line.widths[--right];
                for (int i = 0; i < left; i++)
                    result.add(line.clusters[i], line.widths[i], line.styles[i], line.runs[i]);
                result.add(ELLIPSIS, ellipsis_width, style_of(line, left), run_of(line, left));
                for (int i = right; i < n; i++)
                    result.add(line.clusters[i], line.widths[i], line.styles[i], line.runs[i]);
                break;
            }

            default: {
                var kept = 0;
                var used = 0;
                while (kept < n && used + line.widths[kept] <= budget) used += line.widths[kept++];
                for (int i = 0; i < kept; i++)
                    result.add(line.clusters[i], line.widths[i], line.styles[i], line.runs[i]);
                var replaced = kept < n ? kept : n - 1;
                result.add(
                    ELLIPSIS,
                    ellipsis_width,
                    style_of(line, replaced),
                    run_of(line, replaced)
                );
                break;
            }
        }
        return result;
    }
}
