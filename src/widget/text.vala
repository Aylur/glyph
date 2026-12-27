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
 * Text, split into lines at `\n`. Lines wider than the widget are cut off
 * unless [property@Text:wrap] is set.
 */
// TODO: ellipsizing and spans
public class Glyph.Text : Widget {
    private string[] paragraphs = { "" };
    private int longest = 0;
    private int widest_char = 0;
    private Lines? cached;

    public string content { get; set; default = ""; }
    public Style? style { get; set; }

    /**
     * How lines are aligned relative to each other.
     */
    public Justification justify { get; set; default = Justification.LEFT; }

    /**
     * Whether lines wider than the widget continue on the next line. Lines break
     * at spaces, words that do not fit on a line of their own break anywhere.
     */
    public bool wrap { get; set; }

    public Text(string content = "") {
        Object(content: content);
    }

    construct {
        update_lines();
        notify["content"].connect(() => {
            update_lines();
            queue_resize();
        });
        notify["wrap"].connect(() => {
            cached = null;
            queue_resize();
        });
        notify["style"].connect(() => queue_draw());
        notify["justify"].connect(() => queue_draw());
    }

    private void update_lines() {
        paragraphs = content.split("\n");
        cached = null;
        longest = 0;
        widest_char = 0;
        foreach (var paragraph in paragraphs) {
            longest = int.max(longest, display_width(paragraph));
            unichar c;
            for (int i = 0; paragraph.get_next_char(ref i, out c);) {
                widest_char = int.max(widest_char, char_width(c));
            }
        }
    }

    // `width` is ignored unless wrapping
    private Lines layout(int width) {
        if (!wrap) width = -1;
        if (cached != null && cached.width == width) return cached;

        cached = new Lines(width);
        foreach (var paragraph in paragraphs) {
            if (width < 0) {
                cached.add(paragraph, display_width(paragraph), true);
            } else {
                wrap_paragraph(paragraph, int.max(1, width), cached);
            }
        }
        return cached;
    }

    private static void wrap_paragraph(string text, int width, Lines lines) {
        var line = new StringBuilder();
        var line_width = 0;

        int i = 0;
        while (i < text.length) {
            var spaces_start = i;
            while (i < text.length && text[i] == ' ') i++;
            var spaces = text.substring(spaces_start, i - spaces_start);

            var word_start = i;
            var word_width = 0;
            unichar c;
            for (var next = i; text.get_next_char(ref next, out c) && c != ' '; i = next) {
                word_width += char_width(c);
            }
            var word = text.substring(word_start, i - word_start);

            if (line_width + spaces.length + word_width <= width) {
                line.append(spaces);
                line.append(word);
                line_width += spaces.length + word_width;
                continue;
            }

            // trailing spaces that do not fit are dropped, like spaces at a break
            if (word == "")
                break;

            if (line_width > 0) {
                lines.add(line.str, line_width, false);
                line.truncate();
                line_width = 0;
            }

            if (word_width <= width) {
                line.append(word);
                line_width = word_width;
                continue;
            }

            for (int j = 0; word.get_next_char(ref j, out c);) {
                var char_w = char_width(c);
                if (line_width > 0 && line_width + char_w > width) {
                    lines.add(line.str, line_width, false);
                    line.truncate();
                    line_width = 0;
                }
                line.append_unichar(c);
                line_width += char_w;
            }
        }

        lines.add(line.str, line_width, true);
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        if (orientation == Orientation.HORIZONTAL) {
            minimum = wrap ? widest_char : 0;
            natural = longest;
        } else {
            minimum = natural = layout(for_size).text.length;
        }
    }

    protected override void snapshot(Canvas canvas) {
        var lines = layout(canvas.width);
        var fill = justify == Justification.FILL || justify == Justification.FILL_LAST_LINE;
        var block_width = fill ? canvas.width : int.min(lines.longest, canvas.width);

        for (int i = 0; i < lines.text.length; i++) {
            var extra = int.max(0, block_width - lines.widths[i]);
            switch (justify) {
                case Justification.CENTER:
                    canvas.print(extra / 2, i, lines.text[i], style);
                    break;
                case Justification.RIGHT:
                    canvas.print(extra, i, lines.text[i], style);
                    break;
                case Justification.FILL:
                case Justification.FILL_LAST_LINE:
                    if (justify == Justification.FILL && lines.ends_paragraph[i]) {
                        canvas.print(0, i, lines.text[i], style);
                    } else {
                        print_filled(canvas, 0, i, lines.text[i], extra);
                    }
                    break;
                default:
                    canvas.print(0, i, lines.text[i], style);
                    break;
            }
        }
    }

    private void print_filled(Canvas canvas, int x, int y, string line, int extra) {
        var words = line.split(" ");
        var gaps = words.length - 1;
        for (int i = 0; i < words.length; i++) {
            x += canvas.print(x, y, words[i], style);
            if (i == gaps) break;
            // the leftmost gaps take the remainder
            x += 1 + extra / gaps + (i < extra % gaps ? 1 : 0);
        }
    }
}

internal class Glyph.Lines {
    public int width;
    public string[] text = {};
    public int[] widths = {};
    public bool[] ends_paragraph = {};
    public int longest = 0;

    public Lines(int width) {
        this.width = width;
    }

    public void add(string line, int line_width, bool last) {
        text += line;
        widths += line_width;
        ends_paragraph += last;
        longest = int.max(longest, line_width);
    }
}
