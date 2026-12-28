/**
 * A row of a [class@ListView], which a [class@ListItemFactory] fills with a
 * widget. It shows different items over time as the list is scrolled.
 *
 * For a header, [property@ListItem:item] is the first one of the section. It is
 * never selected or focused.
 */
public class Glyph.ListItem : Object {
    private Widget? _child;

    internal unowned ListView? view;
    internal bool is_header;
    // the one of the view the row is, counting headers
    internal uint line;
    // relative to the content box of the view
    internal int top;
    internal int height;

    /**
     * The item to show. Changes before each [signal@ListItemFactory::bind], and
     * is still the last one while the row is not in use.
     */
    public Object? item { get; private set; }

    /**
     * The position of the item in the list.
     */
    public uint position { get; private set; default = INVALID_LIST_POSITION; }

    /**
     * Whether the item is selected. Nothing shows this unless the widget does.
     */
    public bool selected { get; private set; }

    /**
     * Whether the view has focus and its cursor is on the item. Nothing shows
     * this unless the widget does.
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
 * Creates the widgets of a [class@ListView]. There are only as many as fit on
 * screen, and scrolling uses them again for other items.
 */
public class Glyph.ListItemFactory : Object {
    /**
     * Emitted for a new row, to set [property@ListItem:child].
     */
    public signal void setup(ListItem list_item);

    /**
     * Emitted when the row is about to show [property@ListItem:item].
     */
    public signal void bind(ListItem list_item);

    /**
     * Emitted when the row stops showing [property@ListItem:item], to undo what
     * was done for it in [signal@ListItemFactory::bind].
     */
    public signal void unbind(ListItem list_item);

    /**
     * Emitted when the row is not needed anymore. Not emitted when the view is
     * destroyed, only when its rows are dropped before that, such as by setting
     * [property@ListView:factory] or [property@ListView:model] to null.
     */
    public signal void teardown(ListItem list_item);
}
