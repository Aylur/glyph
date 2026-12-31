/**
 * A single line of editable text.
 *
 * The cursor moves by grapheme cluster. Setting [property@Input:text] clears the
 * undo history.
 *
 * In text that is set, typed or pasted, line breaks turn into spaces and control
 * characters other than tabs are removed. So are the characters that
 * [property@Input:format] does not accept.
 *
 * Keybindings:
 *
 *  - Escape: unfocuses the input
 *  - Enter: emits [signal@Input::activate]
 *  - Left, Ctrl+B: moves back by a character
 *  - Right, Ctrl+F: moves forward by a character
 *  - Ctrl+Left, Alt+Left, Alt+B: moves back by a word
 *  - Ctrl+Right, Alt+Right, Alt+F: moves forward by a word
 *  - Home: moves to the start
 *  - End, Ctrl+E: moves to the end
 *  - Shift with a key that moves the cursor: selects text
 *  - Ctrl+A: selects all
 *  - Backspace, Ctrl+H: deletes the selection or the character before the cursor
 *  - Delete, Ctrl+D: deletes the selection or the character after the cursor
 *  - Ctrl+Backspace, Alt+Backspace: deletes the word before the cursor
 *  - Ctrl+Delete, Alt+Delete, Alt+D: deletes the word after the cursor
 *  - Ctrl+W: deletes back to a space
 *  - Ctrl+U: deletes to the start
 *  - Ctrl+K: deletes to the end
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
 *  - Triple click: selects all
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
     * The cursor position in grapheme clusters, from 0 at the start to the number of
     * clusters at the end. Setting -1 moves it to the end.
     */
    [CCode (notify=false)]
    public int cursor {
        get { return editor.cursor; }
        set { editor.move_to(value < 0 ? editor.length : value); }
    }

    /**
     * The other end of the selection, which reaches from here to the cursor. Equal to
     * [property@Input:cursor] when nothing is selected. Setting the cursor resets it to
     * the same position. Setting -1 selects to the end.
     */
    [CCode (notify=false)]
    public int selection_bound {
        get { return editor.bound; }
        set { editor.select(value < 0 ? editor.length : value, editor.cursor); }
    }

    /**
     * Determines which characters the input takes, null for any. Characters of the
     * current text that are not accepted are removed when this is set or changes, which
     * also clears the undo history.
     */
    [CCode (notify=false)]
    public InputFormat? format {
        get { return editor.format; }
        set {
            if (editor.format == value) return;
            editor.format = value;
            notify_property("format");
        }
    }

    public Style? style { get; set; }

    /**
     * The style of selected text while the widget has focus, null to reverse the colors
     * of [property@Input:style].
     */
    public Style? selection_style { get; set; }

    /**
     * Emitted when the user presses Enter.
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
        var shift = SHIFT in event.modifiers;
        switch (event.key) {
            case HOME:
                editor.move_to(0, shift);
                return true;
            case END:
                editor.move_to(editor.length, shift);
                return true;
            case ENTER:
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
            SHIFT in event.modifiers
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
        if (orientation == HORIZONTAL) {
            minimum = 1;
            // a cell after the text for the cursor
            natural = column(editor.length) + 1;
        } else {
            minimum = natural = 1;
        }
    }

    protected override void draw_content(Canvas canvas) {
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
