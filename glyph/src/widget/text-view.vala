/**
 * Multiple lines of editable text, which scroll when they do not fit.
 *
 * The view is as tall as its text unless there is less space.
 *
 * In text that is set, typed or pasted, line breaks of any kind turn into `\n` and
 * control characters other than tabs are removed. The Tab key moves the focus, so
 * tabs can only be pasted or set.
 *
 * Keybindings, where a row is a line on screen and a line can span several rows with
 * [property@TextView:wrap]:
 *
 *  - Escape: unfocuses the text view
 *  - Enter: starts a new line, left to the application with Ctrl or Alt
 *  - Left, Ctrl+B: moves back by a character
 *  - Right, Ctrl+F: moves forward by a character
 *  - Ctrl+Left, Alt+Left, Alt+B: moves back by a word
 *  - Ctrl+Right, Alt+Right, Alt+F: moves forward by a word
 *  - Up, Down: moves by a row
 *  - Page Up, Page Down: moves by a page
 *  - Home, End: moves to the start or end of the row
 *  - Ctrl+Home, Ctrl+End: moves to the start or end of the text
 *  - Ctrl+E: moves to the end of the line
 *  - Shift with a key that moves the cursor: selects text
 *  - Ctrl+A: selects all
 *  - Backspace, Ctrl+H: deletes the selection or the character before the cursor
 *  - Delete, Ctrl+D: deletes the selection or the character after the cursor
 *  - Ctrl+Backspace, Alt+Backspace: deletes the word before the cursor
 *  - Ctrl+Delete, Alt+Delete, Alt+D: deletes the word after the cursor
 *  - Ctrl+W: deletes back to a space
 *  - Ctrl+U: deletes to the start of the line, or at the start the line break before it
 *  - Ctrl+K: deletes to the end of the line, or at the end the line break after it
 *  - Ctrl+C: copies the selection with [method@Terminal.copy], left to the application without one
 *  - Ctrl+X: cuts the selection with [method@Terminal.copy], left to the application without one
 *  - Ctrl+Z: undoes
 *  - Ctrl+Y, Ctrl+Shift+Z: redoes
 *
 * Mouse:
 *
 *  - Click: moves the cursor
 *  - Shift+Click: extends the selection
 *  - Drag: selects text
 *  - Double click: selects a word, and by word when dragging
 *  - Triple click: selects a line
 *  - Wheel: scrolls
 */
public class Glyph.TextView : Widget, Editable, Scrollable {
    private const int WHEEL_STEP = 3;

    private TextEditor editor;

    private ScrollState scroll_state;
    // whether to scroll to the cursor with the next layout
    private bool follow_cursor = false;
    // where the cursor goes in lines that are long enough while it moves up and down, -1 for
    // where it is
    private int goal_column = -1;
    // what is drawn, which differs from `scroll_state` while printing
    private int drawn_x = 0;
    private int drawn_y = 0;
    private int drawn_width = 0;

    [CCode (notify=false)]
    public string text {
        owned get { return editor.get_text(); }
        set { editor.set_text(value); }
    }

    /**
     * The cursor position in grapheme clusters from the start of the text. A line break
     * counts as one. Setting -1 moves it to the end.
     */
    [CCode (notify=false)]
    public int cursor {
        get { return editor.cursor; }
        set { editor.move_to(value < 0 ? editor.length : value); }
    }

    /**
     * The other end of the selection, which reaches from here to the cursor. Equal to
     * [property@TextView:cursor] when nothing is selected. Setting the cursor resets it
     * to the same position. Setting -1 selects to the end.
     */
    [CCode (notify=false)]
    public int selection_bound {
        get { return editor.bound; }
        set { editor.select(value < 0 ? editor.length : value, editor.cursor); }
    }

    /**
     * Whether lines wider than the widget wrap, see [property@Text:wrap].
     */
    public bool wrap { get; set; }

    public Style? style { get; set; }

    /**
     * The style of selected text while the widget has focus, null to reverse the colors
     * of [property@TextView:style].
     */
    public Style? selection_style { get; set; }

    [CCode (notify=false)]
    public int scroll_x {
        get { return scroll_state.x; }
        set {
            if (scroll_state.move_x(int.max(0, value))) queue_resize();
        }
    }

    [CCode (notify=false)]
    public int scroll_y {
        get { return scroll_state.y; }
        set {
            if (scroll_state.move_y(int.max(0, value))) queue_resize();
        }
    }

    public int max_scroll_x {
        get { return scroll_state.max_x; }
    }

    public int max_scroll_y {
        get { return scroll_state.max_y; }
    }

    public int view_width {
        get { return scroll_state.width; }
    }

    public int view_height {
        get { return scroll_state.height; }
    }

    public TextView(string text = "") {
        Object(text: text);
    }

    construct {
        focusable = true;
        scroll_state = new ScrollState(this);

        editor = new TextEditor(this, true);
        editor.changed.connect(() => {
            notify_property("text");
            on_moved(true);
        });
        editor.moved.connect(on_moved);

        var keys = new KeyController();
        keys.key_pressed.connect(on_key);
        add_controller(keys);

        var click = new ClickController();
        click.button = LEFT;
        click.pressed.connect(on_click);
        click.dragged.connect((event, x, y) => {
            editor.drag(event, position_at_pointer(x, y, true), position_at_pointer(x, y, false));
        });
        click.released.connect(() => {
            editor.release();
            return false;
        });
        click.cancelled.connect(() => editor.release());
        add_controller(click);

        var wheel = new ScrollController();
        wheel.scroll.connect((dx, dy) => scroll_by(dx * WHEEL_STEP, dy * WHEEL_STEP));
        add_controller(wheel);

        notify["wrap"].connect(() => {
            follow_cursor = true;
            queue_resize();
        });
        notify["style"].connect(() => queue_draw());
        notify["selection-style"].connect(() => queue_draw());
    }

    private void on_moved(bool scroll) {
        goal_column = -1;
        follow_cursor = scroll;
        notify_property("cursor");
        notify_property("selection-bound");
        queue_resize();
        if (!scroll) return;
        for (var widget = parent; widget != null; widget = widget.parent)
            (widget as Viewport)?.scroll_to_cursor(this);
    }

    // false when there is nothing left to scroll, which leaves the event to a viewport around
    private bool scroll_by(int dx, int dy) {
        int x, y;
        if (!scroll_state.step(dx, dy, out x, out y)) return false;

        scroll_x = x;
        scroll_y = y;
        return true;
    }

    private bool graphemes() {
        return get_terminal()?.grapheme_clusters ?? false;
    }

    private unowned int[] rows_of(Paragraph paragraph, int width) {
        return paragraph.get_rows(wrap && width >= 0 ? int.max(1, width) : -1, graphemes());
    }

    private int count_rows(int width) {
        var count = 0;
        foreach (var paragraph in editor.paragraphs) count += rows_of(paragraph, width).length;
        return count;
    }

    // where the cursor is in the whole text as it is laid out
    private void locate_cursor(out int row, out int column) {
        int index, offset;
        editor.locate(cursor, out index, out offset);
        row = 0;
        for (int i = 0; i < index; i++) row += rows_of(editor.paragraphs[i], view_width).length;

        var paragraph = editor.paragraphs[index];
        unowned var starts = rows_of(paragraph, view_width);
        var i = starts.length - 1;
        while (i > 0 && starts[i] > offset) i--;
        row += i;
        column = paragraph.width(graphemes(), starts[i], offset);
        // among spaces hanging over the end of the row
        if (wrap)
            column = int.min(column, int.max(0, view_width - 1));
    }

    // the clusters of a row that the cursor can be before, and the position of their paragraph
    private void get_row(
        int row,
        out Paragraph paragraph,
        out int start,
        out int end,
        out int paragraph_position
    ) {
        paragraph_position = 0;
        var index = 0;
        while (
            index < editor.paragraphs.length - 1 &&
            row >= rows_of(editor.paragraphs[index], view_width).length
        ) {
            row -= rows_of(editor.paragraphs[index], view_width).length;
            paragraph_position += editor.paragraphs[index].clusters.length + 1;
            index++;
        }

        paragraph = editor.paragraphs[index];
        unowned var starts = rows_of(paragraph, view_width);
        row = int.min(row, starts.length - 1);
        start = starts[row];
        // the position after the last cluster of a wrapped row is the start of the next one
        end = row < starts.length - 1 ? starts[row + 1] - 1 : paragraph.clusters.length;
    }

    // the position closest to `column`, or that of the cluster there unless `nearest`
    private int position_at(int row, int column, bool nearest) {
        Paragraph paragraph;
        int start, end, paragraph_position;
        get_row(row, out paragraph, out start, out end, out paragraph_position);

        return (
            paragraph_position +
            paragraph.cluster_at_column(column, nearest, graphemes(), start, end)
        );
    }

    // false when there are no more rows, which leaves the key to the widgets around
    private bool move_rows(int rows, bool extend) {
        int row, column;
        locate_cursor(out row, out column);
        var target = (row + rows).clamp(0, count_rows(view_width) - 1);
        if (target == row) {
            if (extend) {
                editor.move_to(rows < 0 ? 0 : editor.length, true);
            } else if (editor.has_selection) {
                editor.move_to(cursor);
            } else {
                return false;
            }
            return true;
        }

        var goal = goal_column >= 0 ? goal_column : column;
        editor.move_to(position_at(target, goal, false), extend);
        goal_column = goal;
        return true;
    }

    private void move_in_row(bool to_end, bool extend) {
        int row, column, start, end, paragraph_position;
        Paragraph paragraph;
        locate_cursor(out row, out column);
        get_row(row, out paragraph, out start, out end, out paragraph_position);
        editor.move_to(paragraph_position + (to_end ? end : start), extend);
    }

    private bool on_key(KeyController controller, KeyEvent event) {
        var ctrl = CTRL in event.modifiers;
        var alt = ALT in event.modifiers;
        var shift = SHIFT in event.modifiers;
        // a row of the last page stays to keep one's place
        var page = int.max(1, view_height - 1);

        switch (event.key) {
            case UP:
                return !ctrl && !alt && move_rows(-1, shift);
            case DOWN:
                return !ctrl && !alt && move_rows(1, shift);
            case PAGE_UP:
                return move_rows(-page, shift);
            case PAGE_DOWN:
                return move_rows(page, shift);
            case HOME:
                if (ctrl) {
                    editor.move_to(0, shift);
                } else {
                    move_in_row(false, shift);
                }
                return true;
            case END:
                if (ctrl) {
                    editor.move_to(editor.length, shift);
                } else {
                    move_in_row(true, shift);
                }
                return true;
            case ENTER:
                if (ctrl || alt) return false;
                editor.insert("\n");
                return true;
            default:
                return editor.handle_key(event);
        }
    }

    private bool on_click(ClickController controller, MouseEvent event, int x, int y) {
        grab_focus();
        editor.press(
            position_at_pointer(x, y, true),
            position_at_pointer(x, y, false),
            x,
            y,
            SHIFT in event.modifiers
        );
        return true;
    }

    private int position_at_pointer(int x, int y, bool nearest) {
        int content_x, content_y, content_width, content_height;
        content_box(out content_x, out content_y, out content_width, out content_height);
        var row = int.max(0, y - content_y + scroll_y);
        return position_at(row, x - content_x + scroll_x, nearest);
    }

    public bool get_cursor_position(out int x, out int y) {
        locate_cursor(out y, out x);
        x -= scroll_x;
        y -= scroll_y;
        return true;
    }

    // with a cell after the longest line for the cursor
    private int natural_width() {
        var longest = 0;
        foreach (var paragraph in editor.paragraphs)
            longest = int.max(longest, paragraph.width(graphemes()));
        return longest + 1;
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = 1;
        natural = orientation == HORIZONTAL ? natural_width() : count_rows(for_size);
    }

    protected override void allocate_content(int width, int height) {
        var max_x = wrap ? 0 : int.max(0, natural_width() - width);
        var max_y = int.max(0, count_rows(width) - height);
        drawn_width = width;
        // printed at another size, which is not where the user scrolled to
        if (is_printing()) {
            drawn_x = scroll_x.clamp(0, max_x);
            drawn_y = scroll_y.clamp(0, max_y);
            return;
        }

        var resized = scroll_state.resize(width, height);
        var x = scroll_x;
        var y = scroll_y;
        if (follow_cursor || resized) {
            follow_cursor = false;
            int row, column;
            locate_cursor(out row, out column);
            x = x.clamp(column - width + 1, column);
            y = y.clamp(row - height + 1, row);
        }

        scroll_state.limit(max_x, max_y);
        scroll_state.move_x(x.clamp(0, max_x));
        scroll_state.move_y(y.clamp(0, max_y));
        drawn_x = scroll_x;
        drawn_y = scroll_y;
    }

    protected override void draw_content(Canvas canvas) {
        if (style != null) canvas.fill(0, 0, canvas.width, canvas.height, " ", style);

        var selected_style = TextEditor.selected_style(style, selection_style);
        // nothing is selected without focus, where the cursor is not shown either
        var selection_start = has_focus ? editor.selection_start : 0;
        var selection_end = has_focus ? editor.selection_end : 0;

        var y = -drawn_y;
        // of the cluster that is drawn
        var position = 0;
        foreach (var paragraph in editor.paragraphs) {
            if (y >= canvas.height) break;

            unowned var starts = rows_of(paragraph, drawn_width);
            unowned var widths = paragraph.get_widths(graphemes());
            for (int row = 0; row < starts.length; row++, y++) {
                if (y < 0 || y >= canvas.height) continue;

                var last = row == starts.length - 1;
                var end = last ? paragraph.clusters.length : starts[row + 1];
                var x = -drawn_x;
                for (int i = starts[row]; i < end && x < canvas.width; i++) {
                    var selected = position + i >= selection_start && position + i < selection_end;
                    var cell_style = selected ? selected_style : style;
                    if (paragraph.clusters[i] == "\t") {
                        canvas.fill(x, y, widths[i], 1, " ", cell_style);
                    } else {
                        canvas.set_cell(x, y, paragraph.clusters[i], cell_style);
                    }
                    x += widths[i];
                }

                // a selected line break, which shows that an empty line is selected
                if (last && position + end >= selection_start && position + end < selection_end)
                    canvas.set_cell(x, y, " ", selected_style);
            }
            position += paragraph.clusters.length + 1;
        }
    }

    public override void dispose() {
        editor.stop_paste();
        base.dispose();
    }
}
