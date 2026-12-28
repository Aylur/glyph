/**
 * A single line of editable text.
 *
 * Typing inserts at the cursor, which moves by grapheme cluster. Besides the
 * arrow keys, Home and End it understands the usual readline bindings: Ctrl+A
 * and Ctrl+E for the start and end, Ctrl+B and Ctrl+F for a character,
 * Alt+B, Alt+F and Ctrl+Left/Right for a word, Ctrl+W and Alt+Backspace to
 * delete the word before the cursor, and Ctrl+U and Ctrl+K to delete to the
 * start and end.
 *
 * Being a single line, line breaks in text that is set, typed or pasted turn
 * into spaces, and other control characters except tabs are left out.
 */
public class Glyph.Input : Widget, Editable {
    private string[] clusters = {};
    private int _cursor = 0;
    // first column shown, so the cursor stays visible in text wider than the input
    private int scroll = 0;

    private unowned Terminal? paste_terminal;
    private ulong paste_handler = 0;

    [CCode (notify=false)]
    public string text {
        owned get { return string.joinv("", clusters); }
        set {
            var sanitized = single_line(value);
            if (string.joinv("", sanitized) == text) return;
            clusters = sanitized;
            _cursor = int.min(_cursor, clusters.length);
            notify_property("text");
            notify_property("cursor");
            queue_resize();
        }
    }

    /**
     * The cursor position in grapheme clusters, from 0 before the first one to
     * the number of clusters after the last one.
     */
    [CCode (notify=false)]
    public int cursor {
        get { return _cursor; }
        set {
            var position = value.clamp(0, clusters.length);
            if (position == _cursor) return;
            _cursor = position;
            notify_property("cursor");
            queue_draw();
        }
    }

    public Style? style { get; set; }

    /**
     * Emitted when Enter is pressed.
     */
    public signal void activate();

    public Input(string text = "") {
        Object(text: text);
    }

    construct {
        focusable = true;

        var keys = new KeyController();
        keys.key_pressed.connect(on_key);
        add_controller(keys);

        var click = new ClickController();
        click.button = MouseButton.LEFT;
        click.pressed.connect(on_click);
        add_controller(click);

        notify["style"].connect(() => queue_draw());
        notify["has-focus"].connect(update_paste);
    }

    private bool graphemes() {
        var terminal = get_terminal();
        return terminal != null && terminal.grapheme_clusters;
    }

    // the width of every cluster, with tabs reaching to the next tab stop
    private int[] widths() {
        var graphemes = graphemes();
        var widths = new int[clusters.length];
        var x = 0;
        for (int i = 0; i < clusters.length; i++) {
            widths[i] = clusters[i] == "\t"
                ? tab_advance(x)
                : cluster_width(clusters[i], graphemes);
            x += widths[i];
        }
        return widths;
    }

    // column where the cluster at `index` starts
    private int column(int index) {
        var widths = widths();
        var x = 0;
        for (int i = 0; i < index && i < widths.length; i++) x += widths[i];
        return x;
    }

    private static string[] single_line(string text) {
        string[] result = {};
        foreach (var cluster in split_graphemes(text)) {
            if (is_newline(cluster)) {
                result += " ";
            } else if (cluster == "\t" || !is_control(cluster.get_char())) {
                result += cluster;
            }
        }
        return result;
    }

    private void insert(string inserted) {
        var added = single_line(inserted);
        if (added.length == 0) return;

        string[] result = {};
        for (int i = 0; i < _cursor; i++) result += clusters[i];
        foreach (var cluster in added) result += cluster;
        for (int i = _cursor; i < clusters.length; i++) result += clusters[i];

        replace(result, _cursor + added.length);
    }

    // removes the clusters from `start` up to `end`
    private void delete_range(int start, int end) {
        start = start.clamp(0, clusters.length);
        end = end.clamp(0, clusters.length);
        if (start >= end) return;

        string[] result = {};
        for (int i = 0; i < start; i++) result += clusters[i];
        for (int i = end; i < clusters.length; i++) result += clusters[i];

        replace(result, start);
    }

    private void replace(string[] result, int new_cursor) {
        clusters = result;
        _cursor = new_cursor;
        notify_property("text");
        notify_property("cursor");
        queue_resize();
    }

    private bool is_space(int index) {
        return clusters[index].get_char().isspace();
    }

    private int word_start(int from) {
        var i = from;
        while (i > 0 && is_space(i - 1)) i--;
        while (i > 0 && !is_space(i - 1)) i--;
        return i;
    }

    private int word_end(int from) {
        var i = from;
        while (i < clusters.length && is_space(i)) i++;
        while (i < clusters.length && !is_space(i)) i++;
        return i;
    }

    private bool on_key(KeyController controller, KeyEvent event) {
        var ctrl = Modifiers.CTRL in event.modifiers;
        var alt = Modifiers.ALT in event.modifiers;

        switch (event.key) {
            case Key.LEFT:
                cursor = ctrl || alt ? word_start(_cursor) : _cursor - 1;
                return true;
            case Key.RIGHT:
                cursor = ctrl || alt ? word_end(_cursor) : _cursor + 1;
                return true;
            case Key.HOME:
                cursor = 0;
                return true;
            case Key.END:
                cursor = clusters.length;
                return true;
            case Key.BACKSPACE:
                if (ctrl || alt) {
                    delete_range(word_start(_cursor), _cursor);
                } else {
                    delete_range(_cursor - 1, _cursor);
                }
                return true;
            case Key.DELETE:
                if (ctrl || alt) {
                    delete_range(_cursor, word_end(_cursor));
                } else {
                    delete_range(_cursor, _cursor + 1);
                }
                return true;
            case Key.ENTER:
                activate();
                return true;
            case Key.CHARACTER:
                break;
            default:
                return false;
        }

        if (ctrl) {
            switch (event.codepoint) {
                case 'a':
                    cursor = 0;
                    return true;
                case 'e':
                    cursor = clusters.length;
                    return true;
                case 'b':
                    cursor = _cursor - 1;
                    return true;
                case 'f':
                    cursor = _cursor + 1;
                    return true;
                case 'd':
                    delete_range(_cursor, _cursor + 1);
                    return true;
                case 'h':
                    delete_range(_cursor - 1, _cursor);
                    return true;
                case 'w':
                    delete_range(word_start(_cursor), _cursor);
                    return true;
                case 'u':
                    delete_range(0, _cursor);
                    return true;
                case 'k':
                    delete_range(_cursor, clusters.length);
                    return true;
                default:
                    return false;
            }
        }

        if (alt) {
            switch (event.codepoint) {
                case 'b':
                    cursor = word_start(_cursor);
                    return true;
                case 'f':
                    cursor = word_end(_cursor);
                    return true;
                case 'd':
                    delete_range(_cursor, word_end(_cursor));
                    return true;
                default:
                    return false;
            }
        }

        if (event.text == "") return false;
        insert(event.text);
        return true;
    }

    private bool on_click(ClickController controller, MouseEvent event, int x, int y) {
        grab_focus();

        int content_x, content_y, content_width, content_height;
        content_box(out content_x, out content_y, out content_width, out content_height);
        var target = x - content_x + scroll;
        var widths = widths();
        var column = 0;
        var index = 0;
        while (index < clusters.length) {
            var width = widths[index];
            // a click on the right half of a cluster goes after it
            if (target < column + (width + 1) / 2)
                break;
            column += width;
            index++;
        }
        cursor = index;
        return true;
    }

    // pasted text goes to the input with focus
    private void update_paste() {
        if (paste_handler != 0) {
            paste_terminal?.disconnect(paste_handler);
            paste_handler = 0;
            paste_terminal = null;
        }

        var root = get_root();
        if (!has_focus || root == null) return;

        paste_terminal = root.terminal;
        paste_handler = root.terminal.pasted.connect((pasted) => {
            // a root that is not on screen shares the terminal with the one that is
            var presented = get_root()?.is_presented() ?? false;
            if (presented) insert(pasted);
        });
    }

    public bool get_cursor_position(out int x, out int y) {
        x = column(_cursor) - scroll;
        y = 0;
        return true;
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        if (orientation == Orientation.HORIZONTAL) {
            minimum = 1;
            // a cell after the text for the cursor
            natural = column(clusters.length) + 1;
        } else {
            minimum = natural = 1;
        }
    }

    protected override void snapshot(Canvas canvas) {
        var width = canvas.width;
        var cursor_column = column(_cursor);
        var end = column(clusters.length);

        if (cursor_column < scroll) scroll = cursor_column;
        if (cursor_column >= scroll + width) scroll = cursor_column - width + 1;
        // no empty space on the right while there is text scrolled off on the left
        scroll = int.max(0, int.min(scroll, end + 1 - width));

        if (style != null) canvas.fill(0, 0, width, canvas.height, " ", style);

        var widths = widths();
        var x = 0;
        for (int i = 0; i < clusters.length; i++) {
            if (x >= scroll && x + widths[i] <= scroll + width) {
                if (clusters[i] == "\t") {
                    canvas.fill(x - scroll, 0, widths[i], 1, " ", style);
                } else {
                    canvas.set_cell(x - scroll, 0, clusters[i], style);
                }
            }
            x += widths[i];
        }
    }

    public override void dispose() {
        if (paste_handler != 0) paste_terminal?.disconnect(paste_handler);
        paste_handler = 0;
        base.dispose();
    }
}
