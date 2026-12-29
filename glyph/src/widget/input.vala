/**
 * A single line of editable text.
 *
 * Typing inserts at the cursor, which moves by grapheme cluster. Besides the
 * arrow keys, Home and End, Ctrl+Left/Right moves by word, and it understands
 * most readline bindings: Ctrl+E for the end, Ctrl+B and Ctrl+F for a
 * character, Alt+B and Alt+F for a word, Alt+Backspace to delete the word
 * before the cursor, Ctrl+W to delete back to a space, and Ctrl+U and Ctrl+K to
 * delete to the start and end.
 *
 * Shift with the keys that move the cursor selects text, and so does dragging
 * the mouse, by word after a double click and all of it after a triple click.
 * Ctrl+A selects everything. Ctrl+C and Ctrl+X copy and cut the selection with
 * [method@Terminal.copy]; without one they are left to the application. Ctrl+Z
 * undoes, and Ctrl+Y or Ctrl+Shift+Z redoes. Setting [property@Input:text]
 * clears the history.
 *
 * Being a single line, line breaks in text that is set, typed or pasted turn
 * into spaces, and other control characters except tabs are left out.
 */
public class Glyph.Input : Widget, Editable {
    private TextEditor editor;
    // first column shown, so the cursor stays visible in text wider than the input
    private int scroll = 0;

    [CCode (notify=false)]
    public string text {
        owned get { return editor.get_text(); }
        set { editor.set_text(value); }
    }

    /**
     * The cursor position in grapheme clusters, from 0 before the first one to
     * the number of clusters after the last one.
     */
    [CCode (notify=false)]
    public int cursor {
        get { return editor.cursor; }
        set { editor.move_to(value); }
    }

    /**
     * The other end of the selection, which is between it and the cursor. The
     * same as [property@Input:cursor] when nothing is selected, which is also what
     * setting the cursor does.
     */
    [CCode (notify=false)]
    public int selection_bound {
        get { return editor.bound; }
        set { editor.select(value, editor.cursor); }
    }

    public Style? style { get; set; }

    /**
     * The style of selected text while the widget has focus, null for
     * [property@Input:style] with its colors reversed.
     */
    public Style? selection_style { get; set; }

    /**
     * Emitted when Enter is pressed.
     */
    public signal void activate();

    public Input(string text = "") {
        Object(text: text);
    }

    construct {
        focusable = true;

        editor = new TextEditor(this, false);
        editor.changed.connect(() => {
            notify_property("text");
            notify_property("cursor");
            notify_property("selection-bound");
            queue_resize();
        });
        editor.moved.connect(() => {
            notify_property("cursor");
            notify_property("selection-bound");
            queue_draw();
        });

        var keys = new KeyController();
        keys.key_pressed.connect(on_key);
        add_controller(keys);

        var click = new ClickController();
        click.button = MouseButton.LEFT;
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

        notify["style"].connect(() => queue_draw());
        notify["selection-style"].connect(() => queue_draw());
    }

    // a single one, see `TextEditor`
    private Paragraph line() {
        return editor.paragraphs[0];
    }

    private bool graphemes() {
        return get_terminal()?.grapheme_clusters ?? false;
    }

    // column where the cluster at `index` starts
    private int column(int index) {
        return line().width(graphemes(), 0, index);
    }

    private bool on_key(KeyController controller, KeyEvent event) {
        var shift = Modifiers.SHIFT in event.modifiers;
        switch (event.key) {
            case Key.HOME:
                editor.move_to(0, shift);
                return true;
            case Key.END:
                editor.move_to(editor.length, shift);
                return true;
            case Key.ENTER:
                activate();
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
            Modifiers.SHIFT in event.modifiers
        );
        return true;
    }

    // the position closest to the pointer, or that of the cluster there unless `nearest`
    private int position_at_pointer(int x, int y, bool nearest) {
        int content_x, content_y, content_width, content_height;
        content_box(out content_x, out content_y, out content_width, out content_height);
        return line().cluster_at_column(x - content_x + scroll, nearest, graphemes());
    }

    public bool get_cursor_position(out int x, out int y) {
        x = column(cursor) - scroll;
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
            natural = column(editor.length) + 1;
        } else {
            minimum = natural = 1;
        }
    }

    protected override void snapshot(Canvas canvas) {
        var width = canvas.width;
        var cursor_column = column(cursor);
        var end = column(editor.length);

        if (cursor_column < scroll) scroll = cursor_column;
        if (cursor_column >= scroll + width) scroll = cursor_column - width + 1;
        // no empty space on the right while there is text scrolled off on the left
        scroll = int.max(0, int.min(scroll, end + 1 - width));

        if (style != null) canvas.fill(0, 0, width, canvas.height, " ", style);

        unowned var clusters = line().clusters;
        var widths = line().get_widths(graphemes());
        var selected_style = TextEditor.selected_style(style, selection_style);
        var x = 0;
        for (int i = 0; i < clusters.length; i++) {
            var selected = has_focus && i >= editor.selection_start && i < editor.selection_end;
            var cell_style = selected ? selected_style : style;
            if (x >= scroll && x + widths[i] <= scroll + width) {
                if (clusters[i] == "\t") {
                    canvas.fill(x - scroll, 0, widths[i], 1, " ", cell_style);
                } else {
                    canvas.set_cell(x - scroll, 0, clusters[i], cell_style);
                }
            }
            x += widths[i];
        }
    }

    public override void dispose() {
        editor.stop_paste();
        base.dispose();
    }
}
