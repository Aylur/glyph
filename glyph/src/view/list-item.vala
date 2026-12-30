/**
 * A row of a [class@ListView]. A [class@ListItemFactory] sets its widget. Rows are
 * reused for other items while scrolling.
 *
 * For a header, [property@ListItem:item] is the first item of the section. A header
 * is never selected or focused.
 */
public class Glyph.ListItem : Object {
    private Widget? _child;

    internal unowned ListView? view;
    internal bool is_header;
    // the one of the view the row is, counting headers
    internal uint line;
    // along the orientation of the view, relative to its content box
    internal int start;
    internal int length;

    /**
     * The item to show. It changes before each [signal@ListItemFactory::bind], and
     * stays set while the row is not in use.
     */
    public Object? item { get; private set; }

    /**
     * The position of the item in the list.
     */
    public uint position { get; private set; default = INVALID_LIST_POSITION; }

    /**
     * Whether the item is selected. The view does not style selected rows, so use this
     * to style [property@ListItem:child].
     */
    public bool selected { get; private set; }

    /**
     * Whether the view has focus and its cursor is on the item. The view does not style
     * the focused row, so use this to style [property@ListItem:child].
     */
    public bool focused { get; private set; }

    [CCode (notify=false)]
    public Widget? child {
        get { return _child; }
        set {
            if (_child == value) return;
            var old = _child;
            _child = value;
            view?.replace_row_child(old, value);
            notify_property("child");
        }
    }

    internal void assign(Object? item, uint position) {
        this.position = position;
        this.item = item;
    }

    internal void set_state(bool selected, bool focused) {
        this.selected = selected;
        this.focused = focused;
    }
}

/**
 * Creates the row widgets of a [class@ListView]. It creates about as many as fit on
 * screen and reuses them for other items while scrolling.
 */
public class Glyph.ListItemFactory : Object {
    /**
     * Emitted for a new row. Set [property@ListItem:child] here.
     */
    public signal void setup(ListItem list_item);

    /**
     * Emitted when the row is about to show [property@ListItem:item].
     */
    public signal void bind(ListItem list_item);

    /**
     * Emitted when the row stops showing [property@ListItem:item]. Undo here what
     * [signal@ListItemFactory::bind] did.
     */
    public signal void unbind(ListItem list_item);

    /**
     * Emitted when the view drops a row, such as after setting
     * [property@ListView:factory] or [property@ListView:model] to null. Not emitted
     * when the view is destroyed.
     */
    public signal void teardown(ListItem list_item);
}
