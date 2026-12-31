/**
 * Text without line breaks, laid out in one or more rows.
 */
internal class Glyph.Paragraph {
    public string text { get; private set; }
    public string[] clusters;

    // the cells of every cluster, with tabs reaching to the next tab stop
    private int[] widths = {};
    // not told by `widths`, since empty arrays are null
    private bool measured = false;
    private bool graphemes;
    // the cluster each row starts with
    private int[]? row_starts;
    private int row_width;

    public Paragraph(string text) {
        this.text = text;
        clusters = split_graphemes(text);
    }

    // the number of clusters before the byte at `offset`, counting the one it is inside of
    public int cluster_at_byte(int offset) {
        var bytes = 0;
        for (int i = 0; i < clusters.length; i++) {
            if (bytes >= offset) return i;
            bytes += clusters[i].length;
        }
        return clusters.length;
    }

    public int byte_of_cluster(int index) {
        var bytes = 0;
        for (int i = 0; i < index; i++) bytes += clusters[i].length;
        return bytes;
    }

    public unowned int[] get_widths(bool graphemes) {
        if (!measured || this.graphemes != graphemes) {
            measured = true;
            this.graphemes = graphemes;
            row_starts = null;
            widths = new int[clusters.length];
            var x = 0;
            for (int i = 0; i < clusters.length; i++) {
                widths[i] = clusters[i] == "\t"
                    ? tab_advance(x)
                    : cluster_width(clusters[i], graphemes);
                x += widths[i];
            }
        }
        return widths;
    }

    public int width(bool graphemes, int start = 0, int end = -1) {
        unowned var widths = get_widths(graphemes);
        var width = 0;
        for (int i = start; i < (end < 0 ? widths.length : end); i++) width += widths[i];
        return width;
    }

    /**
     * The cluster between `start` and `end` at `column` cells from `start`, or with
     * `nearest` the one starting closest to it. Returns `end` past the last one.
     */
    public int cluster_at_column(
        int column,
        bool nearest,
        bool graphemes,
        int start = 0,
        int end = -1
    ) {
        unowned var widths = get_widths(graphemes);
        var x = 0;
        var i = start;
        if (end < 0) end = widths.length;
        while (i < end && column >= x + (nearest ? (widths[i] + 1) / 2 : widths[i]))
            x += widths[i++];
        return i;
    }

    /**
     * Breaks the text into rows of `width` cells, -1 for a single one. Unlike in a
     * [class@TextLayout] each cluster is part of a row, so the cursor can reach it.
     * Spaces can hang over the end of a row.
     */
    public unowned int[] get_rows(int width, bool graphemes) {
        unowned var widths = get_widths(graphemes);
        if (row_starts != null && row_width == width) return row_starts;

        row_width = width;
        row_starts = { 0 };
        if (width < 0 || clusters.length == 0) return row_starts;

        var breaks = new char[text.length];
        Unibreak.set_linebreaks_utf8(text.data, text.length, null, breaks);

        var start = 0;
        var last_break = 0;
        var x = 0;
        var bytes = 0;
        for (int i = 0; i < clusters.length; i++) {
            var is_space = clusters[i].get_char().isspace();
            while (!is_space && i > start && x + widths[i] > width) {
                start = last_break > start ? last_break : i;
                row_starts += start;
                x = this.width(graphemes, start, i);
            }
            x += widths[i];
            bytes += clusters[i].length;
            if (breaks[bytes - 1] != Unibreak.LINEBREAK_NOBREAK) last_break = i + 1;
        }
        // room for the cursor after a full row
        if (x >= width)
            row_starts += clusters.length;
        return row_starts;
    }
}

private enum Glyph.CharKind {
    SPACE,
    WORD,
    PUNCTUATION,
}

internal enum Glyph.EditKind {
    TYPING,
    // of a single cluster
    DELETION,
    OTHER,
}

/**
 * A change that can be undone. Stored in bytes, since the number of clusters depends
 * on the surrounding text.
 */
internal class Glyph.Edit {
    public EditKind kind;
    public int start;
    public string removed;
    public string inserted;
    // before the edit
    public int cursor;
    public int bound;

    /**
     * Extends the edit by the one made right after it. Returns false when `next` is an
     * undo step of its own.
     */
    public bool merge(Edit next) {
        if (kind != next.kind) return false;

        switch (kind) {
            case TYPING:
                if (next.removed != "" || next.start != start + inserted.length) return false;
                if (next.inserted == "\n") return false;
                // a step is a word with the spaces after it
                var last = inserted.get_char(inserted.index_of_nth_char(inserted.char_count() - 1));
                if (last.isspace() && !next.inserted.get_char().isspace()) return false;
                inserted += next.inserted;
                return true;
            case DELETION:
                if (next.start == start) {
                    removed += next.removed;
                } else if (next.start + next.removed.length == start) {
                    removed = next.removed + removed;
                    start = next.start;
                } else {
                    return false;
                }
                return true;
            default:
                return false;
        }
    }
}

/**
 * The shared state and input handling of widgets with editable text:
 *
 *  - text, cursor and selection
 *  - undo history
 *  - key bindings
 *  - clicks and dragging
 *  - pasting
 *
 * Positions count grapheme clusters, with each line break as one.
 */
internal class Glyph.TextEditor : Object {
    internal const int64 MULTI_CLICK_TIME = 400 * TimeSpan.MILLISECOND;

    private unowned Widget widget;
    private bool multiline;
    private InputFormat? _format;

    private GenericArray<Edit> undo_steps = new GenericArray<Edit>();
    private GenericArray<Edit> redo_steps = new GenericArray<Edit>();
    // whether the next edit can be part of the last step
    private bool step_open = false;

    // 1 to select by cluster, 2 by word and 3 by line
    private int clicks = 0;
    private int64 click_time = 0;
    private int click_x = 0;
    private int click_y = 0;
    private bool dragging = false;
    // what the press selected, which stays selected while dragging
    private int anchor_start = 0;
    private int anchor_end = 0;

    private unowned Terminal? paste_terminal;
    private ulong paste_handler = 0;

    // at least one
    public GenericArray<Paragraph> paragraphs = new GenericArray<Paragraph>();
    public int cursor { get; private set; default = 0; }
    // where the selection starts or ends opposite of the cursor, the same as it for none
    public int bound { get; private set; default = 0; }
    public int length { get; private set; default = 0; }

    public int selection_start {
        get { return int.min(cursor, bound); }
    }

    public int selection_end {
        get { return int.max(cursor, bound); }
    }

    public bool has_selection {
        get { return cursor != bound; }
    }

    // only for a single line
    public InputFormat? format {
        get { return _format; }
        set {
            if (_format == value) return;
            if (_format != null) _format.changed.disconnect(reformat);
            _format = value;
            if (_format != null) _format.changed.connect(reformat);
            reformat();
        }
    }

    // the text changed, and maybe the cursor
    public signal void changed();
    // only the cursor or the selection changed
    public signal void moved(bool scroll);

    public TextEditor(Widget widget, bool multiline) {
        this.widget = widget;
        this.multiline = multiline;
        paragraphs.add(new Paragraph(""));
        widget.notify["has-focus"].connect(update_paste);
    }

    public string get_text() {
        var lines = new string[paragraphs.length];
        for (int i = 0; i < lines.length; i++) lines[i] = paragraphs[i].text;
        return string.joinv("\n", lines);
    }

    public void set_text(string text) {
        var lines = sanitize(text);
        if (_format != null) lines = { accepted(lines[0], "", "") };
        if (string.joinv("\n", lines) == get_text()) return;

        paragraphs = new GenericArray<Paragraph>();
        foreach (var line in lines) paragraphs.add(new Paragraph(line));
        update_length();
        cursor = int.min(cursor, length);
        bound = int.min(bound, length);
        clear_history();
        changed();
    }

    private void clear_history() {
        undo_steps = new GenericArray<Edit>();
        redo_steps = new GenericArray<Edit>();
        step_open = false;
    }

    private void reformat() {
        if (_format == null) return;
        // undoing could bring back text that is not accepted anymore
        clear_history();
        set_text(get_text());
    }

    // the characters of `text` that `format` accepts between `before` and `after`
    private string accepted(string text, string before, string after) {
        var result = new StringBuilder(before);
        foreach (var cluster in split_graphemes(text)) {
            if (_format.accepts(result.str, cluster, after)) result.append(cluster);
        }
        return result.str.substring(before.length);
    }

    // with `extend` the selection reaches there, otherwise there is none afterwards
    public void move_to(int position, bool extend = false) {
        select(extend ? bound : position, position);
    }

    public void select(int bound, int cursor, bool scroll = true) {
        bound = bound.clamp(0, length);
        cursor = cursor.clamp(0, length);
        if (bound == this.bound && cursor == this.cursor) return;
        this.bound = bound;
        this.cursor = cursor;
        step_open = false;
        moved(scroll);
    }

    // the paragraph `position` is in, and the number of clusters before it there
    public void locate(int position, out int paragraph, out int offset) {
        paragraph = 0;
        offset = position;
        while (
            paragraph < paragraphs.length - 1 && offset > paragraphs[paragraph].clusters.length
        ) {
            offset -= paragraphs[paragraph].clusters.length + 1;
            paragraph++;
        }
    }

    public int position_of(int paragraph, int offset) {
        var position = offset;
        for (int i = 0; i < paragraph; i++) position += paragraphs[i].clusters.length + 1;
        return position;
    }

    private void update_length() {
        length = position_of(
            paragraphs.length - 1,
            paragraphs[paragraphs.length - 1].clusters.length
        );
    }

    // the lines of `text`, a single one with spaces in place of line breaks unless `multiline`
    private string[] sanitize(string text) {
        string[] lines = {};
        var line = new StringBuilder();
        foreach (var cluster in split_graphemes(text)) {
            if (is_newline(cluster)) {
                if (multiline) {
                    lines += line.str;
                    line.truncate();
                } else {
                    line.append_c(' ');
                }
            } else if (cluster == "\t" || !is_control(cluster.get_char())) {
                line.append(cluster);
            }
        }
        lines += line.str;
        return lines;
    }

    private int byte_of(int position) {
        int paragraph, offset;
        locate(position, out paragraph, out offset);
        var bytes = paragraphs[paragraph].byte_of_cluster(offset);
        for (int i = 0; i < paragraph; i++) bytes += paragraphs[i].text.length + 1;
        return bytes;
    }

    private void locate_byte(int position, out int paragraph, out int offset) {
        paragraph = 0;
        offset = position;
        while (paragraph < paragraphs.length - 1 && offset > paragraphs[paragraph].text.length) {
            offset -= paragraphs[paragraph].text.length + 1;
            paragraph++;
        }
    }

    private string slice(int start_byte, int end_byte) {
        int first, first_offset, last, last_offset;
        locate_byte(start_byte, out first, out first_offset);
        locate_byte(end_byte, out last, out last_offset);
        if (first == last)
            return paragraphs[first].text.substring(first_offset, last_offset - first_offset);

        var result = new StringBuilder(paragraphs[first].text.substring(first_offset));
        for (int i = first + 1; i < last; i++) result.append_c('\n').append(paragraphs[i].text);
        result.append_c('\n').append(paragraphs[last].text.substring(0, last_offset));
        return result.str;
    }

    // returns the position after `text`, which has to be sanitized
    private int splice(int start_byte, int end_byte, string text) {
        int first, first_offset, last, last_offset;
        locate_byte(start_byte, out first, out first_offset);
        locate_byte(end_byte, out last, out last_offset);
        var before = paragraphs[first].text.substring(0, first_offset);
        var after = paragraphs[last].text.substring(last_offset);

        // splitting an empty string results in no lines at all
        var lines = text == "" ? new string[] { "" } : text.split("\n");
        lines[0] = before + lines[0];
        var inserted_end = lines[lines.length - 1].length;
        lines[lines.length - 1] = lines[lines.length - 1] + after;

        // split into clusters again, since what is typed can join the one before the cursor
        paragraphs.remove_range(first, last - first + 1);
        for (int i = 0; i < lines.length; i++)
            paragraphs.insert(first + i, new Paragraph(lines[i]));
        update_length();

        var paragraph = first + lines.length - 1;
        return position_of(paragraph, paragraphs[paragraph].cluster_at_byte(inserted_end));
    }

    // in place of the selection
    public void insert(string text, EditKind kind = OTHER) {
        var sanitized = string.joinv("\n", sanitize(text));
        if (_format != null) {
            var current = get_text();
            sanitized = accepted(
                sanitized,
                current.substring(0, byte_of(selection_start)),
                current.substring(byte_of(selection_end))
            );
        }
        if (sanitized != "") replace(selection_start, selection_end, sanitized, kind);
    }

    // the selection instead when there is one
    private void delete_range(int start, int end, EditKind kind = OTHER) {
        if (has_selection) {
            replace(selection_start, selection_end, "", OTHER);
        } else {
            replace(start, end, "", kind);
        }
    }

    private void replace(int start, int end, string text, EditKind kind) {
        start = start.clamp(0, length);
        end = end.clamp(start, length);
        if (start == end && text == "") return;

        var edit = new Edit();
        edit.kind = kind;
        edit.start = byte_of(start);
        var end_byte = byte_of(end);
        edit.removed = slice(edit.start, end_byte);
        edit.inserted = text;
        edit.cursor = cursor;
        edit.bound = bound;

        var position = splice(edit.start, end_byte, text);
        cursor = position;
        bound = position;

        redo_steps = new GenericArray<Edit>();
        var merged = step_open && undo_steps[undo_steps.length - 1].merge(edit);
        if (!merged) undo_steps.add(edit);
        step_open = true;
        changed();
    }

    private void undo() {
        if (undo_steps.length == 0) return;
        var edit = undo_steps.steal_index(undo_steps.length - 1);
        redo_steps.add(edit);
        step_open = false;

        splice(edit.start, edit.start + edit.inserted.length, edit.removed);
        cursor = edit.cursor;
        bound = edit.bound;
        changed();
    }

    private void redo() {
        if (redo_steps.length == 0) return;
        var edit = redo_steps.steal_index(redo_steps.length - 1);
        undo_steps.add(edit);
        step_open = false;

        var position = splice(edit.start, edit.start + edit.removed.length, edit.inserted);
        cursor = position;
        bound = position;
        changed();
    }

    private void copy_selection() {
        widget.get_terminal()?.copy(slice(byte_of(selection_start), byte_of(selection_end)));
    }

    /**
     * Handles a press on the cluster at `under`, with `nearest` the position closest to
     * the pointer. `x` and `y` tell whether it is in the same place as the last press.
     */
    public void press(int nearest, int under, int x, int y, bool extend) {
        var time = GLib.get_monotonic_time();
        var repeated = time - click_time < MULTI_CLICK_TIME && x == click_x && y == click_y;
        clicks = repeated && !extend ? clicks % 3 + 1 : 1;
        click_time = time;
        click_x = x;
        click_y = y;
        dragging = true;

        if (extend) {
            anchor_start = anchor_end = bound;
        } else {
            unit_at(nearest, under, out anchor_start, out anchor_end);
        }
        select_to(nearest, under);
    }

    public void drag(MouseEvent event, int nearest, int under) {
        // the release was missed
        if (event.button != LEFT)
            dragging = false;
        if (dragging) select_to(nearest, under);
    }

    public void release() {
        dragging = false;
    }

    private void select_to(int nearest, int under) {
        int start, end;
        unit_at(nearest, under, out start, out end);
        if (start < anchor_start) {
            select(anchor_end, start);
        } else {
            select(anchor_start, int.max(anchor_end, end));
        }
    }

    // what a click selects there
    private void unit_at(int nearest, int under, out int start, out int end) {
        start = end = nearest;
        if (clicks < 2) return;

        int paragraph, offset;
        locate(under, out paragraph, out offset);
        unowned var clusters = paragraphs[paragraph].clusters;
        var line = under - offset;
        start = 0;
        end = clusters.length;
        if (clicks == 2 && clusters.length > 0) {
            start = int.min(offset, clusters.length - 1);
            end = start + 1;
            var kind = kind_of(clusters[start]);
            while (start > 0 && kind_of(clusters[start - 1]) == kind) start--;
            while (end < clusters.length && kind_of(clusters[end]) == kind) end++;
        }
        start += line;
        end += line;
    }

    private static CharKind kind_of(string cluster) {
        var c = cluster.get_char();
        if (c.isspace()) return SPACE;
        return c.ispunct() && c != '_' ? CharKind.PUNCTUATION : CharKind.WORD;
    }

    private CharKind kind_at(int position) {
        int paragraph, offset;
        locate(position, out paragraph, out offset);
        unowned var clusters = paragraphs[paragraph].clusters;
        return offset == clusters.length ? CharKind.SPACE : kind_of(clusters[offset]);
    }

    // punctuation next to each other is a word of its own
    private int word_start() {
        var i = cursor;
        while (i > 0 && kind_at(i - 1) == SPACE) i--;
        if (i == 0) return 0;
        var kind = kind_at(i - 1);
        while (i > 0 && kind_at(i - 1) == kind) i--;
        return i;
    }

    private int word_end() {
        var i = cursor;
        while (i < length && kind_at(i) == SPACE) i++;
        if (i == length) return length;
        var kind = kind_at(i);
        while (i < length && kind_at(i) == kind) i++;
        return i;
    }

    // of the word with the punctuation in it, which is what Ctrl+W deletes in a shell
    private int spaced_word_start() {
        var i = cursor;
        while (i > 0 && kind_at(i - 1) == SPACE) i--;
        while (i > 0 && kind_at(i - 1) != SPACE) i--;
        return i;
    }

    private int line_start() {
        int paragraph, offset;
        locate(cursor, out paragraph, out offset);
        return cursor - offset;
    }

    private int line_end() {
        int paragraph, offset;
        locate(cursor, out paragraph, out offset);
        return cursor - offset + paragraphs[paragraph].clusters.length;
    }

    // without `extend` a selection ends at its start
    private void move_back(bool extend) {
        move_to(has_selection && !extend ? selection_start : cursor - 1, extend);
    }

    private void move_forward(bool extend) {
        move_to(has_selection && !extend ? selection_end : cursor + 1, extend);
    }

    public bool handle_key(KeyEvent event) {
        var ctrl = CTRL in event.modifiers;
        var alt = ALT in event.modifiers;
        var shift = SHIFT in event.modifiers;

        switch (event.key) {
            case LEFT:
                if (ctrl || alt) {
                    move_to(word_start(), shift);
                } else {
                    move_back(shift);
                }
                return true;
            case RIGHT:
                if (ctrl || alt) {
                    move_to(word_end(), shift);
                } else {
                    move_forward(shift);
                }
                return true;
            case BACKSPACE:
                if (ctrl || alt) {
                    delete_range(word_start(), cursor);
                } else {
                    delete_range(cursor - 1, cursor, DELETION);
                }
                return true;
            case DELETE:
                if (ctrl || alt) {
                    delete_range(cursor, word_end());
                } else {
                    delete_range(cursor, cursor + 1, DELETION);
                }
                return true;
            case ESCAPE:
                if (ctrl || alt || shift) return false;
                widget.get_root().focus_widget = null;
                return true;
            case CHARACTER:
                break;
            default:
                return false;
        }

        if (ctrl) {
            switch (event.codepoint) {
                case 'a':
                    // what is shown stays in place instead of jumping to the end
                    select(0, length, false);
                    return true;
                case 'e':
                    move_to(line_end(), shift);
                    return true;
                case 'b':
                    move_back(shift);
                    return true;
                case 'f':
                    move_forward(shift);
                    return true;
                case 'd':
                    delete_range(cursor, cursor + 1, DELETION);
                    return true;
                case 'h':
                    delete_range(cursor - 1, cursor, DELETION);
                    return true;
                case 'w':
                    delete_range(spaced_word_start(), cursor);
                    return true;
                case 'u':
                    // the line break when there is nothing else left
                    var start = line_start();
                    delete_range(start == cursor ? cursor - 1 : start, cursor);
                    return true;
                case 'k':
                    var end = line_end();
                    delete_range(cursor, end == cursor ? cursor + 1 : end);
                    return true;
                case 'c':
                    // left to the application otherwise, where it often quits
                    if (!has_selection)
                        return false;
                    copy_selection();
                    return true;
                case 'x':
                    if (!has_selection) return false;
                    copy_selection();
                    delete_range(cursor, cursor);
                    return true;
                case 'z':
                    if (shift) {
                        redo();
                    } else {
                        undo();
                    }
                    return true;
                case 'y':
                    redo();
                    return true;
                default:
                    return false;
            }
        }

        if (alt) {
            switch (event.codepoint) {
                case 'b':
                    move_to(word_start(), shift);
                    return true;
                case 'f':
                    move_to(word_end(), shift);
                    return true;
                case 'd':
                    delete_range(cursor, word_end());
                    return true;
                default:
                    return false;
            }
        }

        if (event.text == "") return false;
        insert(event.text, TYPING);
        return true;
    }

    // pasted text goes to the widget with focus
    private void update_paste() {
        stop_paste();

        var root = widget.get_root();
        if (!widget.has_focus || root == null) return;

        paste_terminal = root.terminal;
        paste_handler = root.terminal.pasted.connect((pasted) => {
            // a root that is not on screen shares the terminal with the one that is
            var presented = widget.get_root()?.is_presented() ?? false;
            if (presented) insert(pasted);
        });
    }

    public void stop_paste() {
        if (paste_handler != 0) paste_terminal?.disconnect(paste_handler);
        paste_handler = 0;
        paste_terminal = null;
    }

    // the style of selected text for a widget with `style`
    public static Style selected_style(Style? style, Style? selection_style) {
        if (selection_style != null) return selection_style;
        return new Style(
            style?.fg,
            style?.bg,
            (style?.attributes ?? Attributes.NONE) ^ Attributes.REVERSE,
            style?.underline ?? Underline.NONE,
            style?.underline_color
        );
    }
}
