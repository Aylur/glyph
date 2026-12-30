/**
 * A scrolling list with a row for each item of a [iface@Gio.ListModel]. Only the rows
 * on screen have widgets, so the model can be of any length. The
 * [property@ListView:factory] creates them.
 *
 * Set a [property@ListView:header-factory] to show a header above each section of
 * the model.
 *
 * Items are arranged and scrolled along [property@Orientable:orientation], which is
 * vertical by default, and fill the view in the other direction.
 *
 * The view is as long as its rows unless there is less space. Inside of a
 * [class@Viewport] it would then create a widget for each item, so set a
 * [property@ListView:max-content-height] there, or a
 * [property@ListView:max-content-width] when it is horizontal.
 *
 * Keybindings:
 *
 *  - Up, Down, K, J: moves the cursor by an item and selects it when vertical
 *  - Left, Right, H, L: moves the cursor by an item and selects it when horizontal
 *  - Page Up, Page Down: moves the cursor by a page and selects the item
 *  - Home, End: moves the cursor to the first or last item and selects it
 *  - Shift with a key that moves the cursor: selects everything up to the cursor
 *  - Ctrl with a key that moves the cursor: moves without selecting
 *  - Space: selects or unselects the item at the cursor
 *  - Ctrl+A: selects all
 *  - Enter: emits [signal@ListView::activate]
 *
 * Mouse:
 *
 *  - Click: selects the item
 *  - Shift+Click: selects everything up to the item
 *  - Ctrl+Click: selects or unselects the item
 *  - Double click: emits [signal@ListView::activate]
 *  - Wheel: scrolls
 *
 * Selecting more than one item requires a [class@MultiSelection].
 */
public class Glyph.ListView : Container, Orientable, Scrollable {
    private const int WHEEL_STEP = 3;

    // Lengths are along the orientation: the height of rows when vertical and their width when
    // horizontal. The other axis is the cross axis.
    private Orientation _orientation = VERTICAL;

    private SelectionModel? _model;
    private ListItemFactory? _factory;
    private ListItemFactory? _header_factory;

    // A line is an item or the header of a section, which is above the first item in it. The
    // ones on screen have a row.
    private GenericArray<ListItem> rows = new GenericArray<ListItem>();
    // rows that are not in use
    private GenericArray<ListItem> pool = new GenericArray<ListItem>();
    private GenericArray<ListItem> header_pool = new GenericArray<ListItem>();

    // the position of the first item in each section, empty without headers
    private uint[] sections = {};

    // of every item and header in a view `lengths_cross` wide, -1 for those that were not shown yet
    private int[] lengths = {};
    private int[] header_lengths = {};
    private int lengths_cross = -1;
    // these stand in for the lengths not known, 0 before there are any. They do not change while
    // scrolling, which would move `scroll_y`.
    private int estimate = 0;
    private int header_estimate = 0;
    private int measured_total = -1;

    // whether there were rows to measure the cross size of
    private bool sampled = false;
    // of the largest row so far, so the view does not change its size while scrolling
    private int minimum_cross = 0;
    private int natural_cross = 0;

    // the first line on screen and how many cells of it are not. The scroll position follows from
    // it, so it stays in place when the rows before turn out to be of another length.
    private uint first_line = 0;
    private int first_offset = 0;

    private ScrollState scroll_state;
    // for the next layout
    private int scroll_target = -1;
    private int scroll_delta = 0;
    private uint revealed = INVALID_LIST_POSITION;
    // along with the item when it is the first one of a section
    private bool reveal_header = true;

    // 0 without items
    private uint cursor = 0;
    private Object? cursor_item;
    // where selecting with Shift starts
    private uint anchor = 0;

    private int64 click_time = 0;
    private uint clicked = INVALID_LIST_POSITION;

    [CCode (notify=false)]
    public SelectionModel? model {
        get { return _model; }
        set {
            if (_model == value) return;

            drop_rows();
            if (_model != null) {
                _model.items_changed.disconnect(on_items_changed);
                _model.selection_changed.disconnect(on_selection_changed);
                var sections_model = _model as SectionModel;
                if (sections_model != null)
                    sections_model.sections_changed.disconnect(on_sections_changed);
            }
            _model = value;
            if (_model != null) {
                _model.items_changed.connect(on_items_changed);
                _model.selection_changed.connect(on_selection_changed);
                var sections_model = _model as SectionModel;
                if (sections_model != null)
                    sections_model.sections_changed.connect(on_sections_changed);
            }

            first_line = anchor = 0;
            first_offset = 0;
            scroll_target = -1;
            scroll_delta = 0;
            revealed = INVALID_LIST_POSITION;
            reset_lengths();
            set_cursor(0);
            follow_selection();
            queue_resize();
            notify_property("model");
        }
    }

    [CCode (notify=false)]
    public ListItemFactory? factory {
        get { return _factory; }
        set {
            if (_factory == value) return;
            drop_rows();
            _factory = value;
            reset_lengths();
            queue_resize();
            notify_property("factory");
        }
    }

    /**
     * Creates the section headers when the model is a [iface@SectionModel], null for no
     * headers.
     */
    [CCode (notify=false)]
    public ListItemFactory? header_factory {
        get { return _header_factory; }
        set {
            if (_header_factory == value) return;
            drop_rows();
            _header_factory = value;
            // the same item stays on top
            uint position;
            locate_line(first_line, out position);
            reset_lengths();
            // but the first header shows when nothing is scrolled
            if (first_line > 0 || first_offset > 0)
                first_line = line_of(position);
            queue_resize();
            notify_property("header-factory");
        }
    }

    [CCode (notify=false)]
    public Orientation orientation {
        get { return _orientation; }
        set {
            if (_orientation == value) return;
            _orientation = value;
            first_offset = 0;
            scroll_target = -1;
            scroll_delta = 0;
            reset_lengths();
            queue_resize();
            notify_property("orientation");
        }
    }

    /**
     * The maximum natural height in cells without border and padding, -1 for no limit.
     */
    public int max_content_height { get; set; default = -1; }

    /**
     * The maximum natural width in cells without border and padding, -1 for no limit.
     */
    public int max_content_width { get; set; default = -1; }

    /**
     * The first column shown, always 0 when vertical. The width of items that have not
     * been on screen is an estimate, so this can change when they are shown.
     */
    [CCode (notify=false)]
    public int scroll_x {
        get { return scroll_state.x; }
        set { if (_orientation == HORIZONTAL) scroll_along(value); }
    }

    /**
     * The first row of cells shown, always 0 when horizontal. The height of items that
     * have not been on screen is an estimate, so this can change when they are shown.
     */
    [CCode (notify=false)]
    public int scroll_y {
        get { return scroll_state.y; }
        set { if (_orientation == VERTICAL) scroll_along(value); }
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

    /**
     * Emitted when the user presses Enter on an item or double clicks it.
     */
    public signal void activate(uint position);

    public ListView(SelectionModel? model = null, ListItemFactory? factory = null) {
        Object(model: model, factory: factory);
    }

    construct {
        focusable = true;
        scroll_state = new ScrollState(this);

        var keys = new KeyController();
        keys.key_pressed.connect(on_key);
        add_controller(keys);

        var click = new ClickController();
        click.button = LEFT;
        click.pressed.connect(on_click);
        add_controller(click);

        var wheel = new ScrollController();
        wheel.scroll.connect((dx, dy) => {
            return scroll_by((_orientation == HORIZONTAL ? dx : dy) * WHEEL_STEP);
        });
        add_controller(wheel);

        notify["has-focus"].connect(update_rows);
        notify["max-content-height"].connect(() => queue_resize());
        notify["max-content-width"].connect(() => queue_resize());
    }

    private int scroll_position() {
        return _orientation == HORIZONTAL ? scroll_state.x : scroll_state.y;
    }

    private int max_scroll() {
        return _orientation == HORIZONTAL ? scroll_state.max_x : scroll_state.max_y;
    }

    private int view_length() {
        return _orientation == HORIZONTAL ? scroll_state.width : scroll_state.height;
    }

    private bool move_scroll(int position) {
        return _orientation == HORIZONTAL
            ? scroll_state.move_x(position)
            : scroll_state.move_y(position);
    }

    private void scroll_along(int position) {
        var target = int.max(0, position);
        if (!move_scroll(target)) return;
        scroll_target = target;
        scroll_delta = 0;
        revealed = INVALID_LIST_POSITION;
        queue_resize();
    }

    /**
     * Scrolls the minimum distance to show an item on the next frame. For the first item
     * of a section this includes the header.
     */
    public void scroll_to(uint position) {
        reveal_item(position, true);
    }

    private void reveal_item(uint position, bool with_header) {
        if (position >= count()) return;
        revealed = position;
        reveal_header = with_header;
        queue_resize();
    }

    public override List<Widget> get_children() {
        var children = new List<Widget>();
        for (int i = rows.length - 1; i >= 0; i--) {
            if (rows[i].child != null) children.prepend(rows[i].child);
        }
        return children;
    }

    public override void insert_child(Widget child, Widget? before = null) {
        critical("insert_child: the rows of a %s come from its factory", get_type().name());
    }

    public override void remove_child(Widget child) {
        foreach (var list in new GenericArray<ListItem>[] { rows, pool, header_pool }) {
            foreach (var row in list) {
                if (row.child != child) continue;
                row.child = null;
                return;
            }
        }
    }

    internal void replace_row_child(Widget? old, Widget? child) {
        if (old != null) base.remove_child(old);
        if (child != null) base.insert_child(child, null);
    }

    private uint count() {
        return _model != null && _factory != null ? _model.get_n_items() : 0;
    }

    private uint count_lines() {
        var n_items = count();
        return n_items > 0 ? n_items + sections.length : 0;
    }

    // how many sections start at or before `position`
    private uint sections_until(uint position) {
        uint low = 0;
        uint high = sections.length;
        while (low < high) {
            var middle = (low + high) / 2;
            if (sections[middle] <= position) {
                low = middle + 1;
            } else {
                high = middle;
            }
        }
        return low;
    }

    private bool starts_section(uint position) {
        var until = sections_until(position);
        return until > 0 && sections[until - 1] == position;
    }

    private uint line_of(uint position) {
        return position + sections_until(position);
    }

    // returns whether the line is a header, which `position` is the first item below of
    private bool locate_line(uint line, out uint position) {
        // the header of section `i` is on line `sections[i] + i`
        uint low = 0;
        uint high = sections.length;
        while (low < high) {
            var middle = (low + high) / 2;
            if (sections[middle] + middle <= line) {
                low = middle + 1;
            } else {
                high = middle;
            }
        }
        if (low > 0 && sections[low - 1] + low - 1 == line) {
            position = sections[low - 1];
            return true;
        }
        position = line - low;
        return false;
    }

    private void update_sections() {
        sections = {};
        var model = _model as SectionModel;
        if (_header_factory == null || model == null) return;

        var n_items = model.get_n_items();
        uint position = 0;
        while (position < n_items) {
            uint start, end;
            model.get_section(position, out start, out end);
            sections += position;
            position = uint.max(end, position + 1);
        }
    }

    private void update_row(ListItem row) {
        if (row.is_header) return;
        row.set_state(_model.is_selected(row.position), has_focus && row.position == cursor);
    }

    private void update_rows() {
        foreach (var row in rows) update_row(row);
    }

    private ListItemFactory factory_of(ListItem row) {
        return row.is_header ? _header_factory : _factory;
    }

    // the row of a line, with its current length
    private ListItem realize(uint line) {
        var index = 0;
        while (index < rows.length && rows[index].line < line) index++;
        if (index < rows.length && rows[index].line == line) return rows[index];

        uint position;
        var is_header = locate_line(line, out position);
        var unused = is_header ? header_pool : pool;
        ListItem row;
        if (unused.length > 0) {
            row = unused.steal_index(unused.length - 1);
        } else {
            row = new ListItem();
            row.view = this;
            row.is_header = is_header;
            factory_of(row).setup(row);
        }
        row.line = line;
        row.assign(_model.get_item(position), position);
        update_row(row);
        rows.insert(index, row);
        factory_of(row).bind(row);
        measure_row(row);
        return row;
    }

    private void measure_row(ListItem row) {
        int minimum = 0, natural = 0;
        row.child?.measure(_orientation, lengths_cross, out minimum, out natural);
        // without a length every row after it would be on screen as well
        natural = int.max(1, natural);
        row.length = natural;
        if (lengths_cross < 0) return;
        if (row.is_header) {
            header_lengths[sections_until(row.position) - 1] = natural;
        } else {
            lengths[row.position] = natural;
        }
    }

    private void recycle(ListItem row) {
        var focus = get_root()?.focus_widget;
        var child = row.child;
        // it would be on another item once the row is used again
        if (focus != null && child != null && (focus == child || child.is_ancestor_of(focus)))
            grab_focus();
        factory_of(row).unbind(row);
        if (row.is_header) {
            header_pool.add(row);
        } else {
            pool.add(row);
        }
    }

    private void trim_pools(int length) {
        foreach (var unused in new GenericArray<ListItem>[] { pool, header_pool }) {
            while (unused.length > length) {
                var row = unused.steal_index(unused.length - 1);
                factory_of(row).teardown(row);
                row.child = null;
                row.view = null;
            }
        }
    }

    private void drop_rows() {
        while (rows.length > 0) recycle(rows.steal_index(rows.length - 1));
        trim_pools(0);
    }

    private void reset_lengths() {
        update_sections();
        uint n_items = _model?.get_n_items() ?? 0;
        lengths = new int[n_items];
        header_lengths = new int[sections.length];
        forget_lengths(-1);
        sampled = false;
        minimum_cross = natural_cross = 0;
    }

    private void forget_lengths(int cross) {
        for (int i = 0; i < lengths.length; i++) lengths[i] = -1;
        for (int i = 0; i < header_lengths.length; i++) header_lengths[i] = -1;
        lengths_cross = cross;
        estimate = header_estimate = 0;
    }

    private int average_length(bool headers) {
        var sum = 0;
        var n = 0;
        foreach (var row in rows) {
            if (row.is_header != headers) continue;
            sum += row.length;
            n++;
        }
        return n > 0 ? int.max(1, (sum + n / 2) / n) : 0;
    }

    private void update_estimates() {
        if (estimate == 0) estimate = average_length(false);
        if (header_estimate == 0) header_estimate = average_length(true);
    }

    private static int known(int length, int estimate) {
        return length >= 0 ? length : int.max(1, estimate);
    }

    private int length_at(uint line) {
        uint position;
        return locate_line(line, out position)
            ? known(header_lengths[sections_until(position) - 1], header_estimate)
            : known(lengths[position], estimate);
    }

    // of all lines before `line`
    private int length_until(uint line) {
        var n_items = lengths.length;
        var n_headers = sections.length;
        if (line < count_lines()) {
            uint position;
            var is_header = locate_line(line, out position);
            n_items = (int)position;
            n_headers = (int)sections_until(position) - (is_header ? 1 : 0);
        }

        var length = 0;
        for (int i = 0; i < n_items; i++) length += known(lengths[i], estimate);
        for (int i = 0; i < n_headers; i++) length += known(header_lengths[i], header_estimate);
        return length;
    }

    private int total_length() {
        return length_until(count_lines());
    }

    private void set_cursor(uint position) {
        cursor = position;
        cursor_item = _model?.get_item(position);
        update_rows();
    }

    private void follow_selection() {
        var single = _model as SingleSelection;
        if (single == null || single.selected == INVALID_LIST_POSITION) return;
        if (single.selected == cursor) return;
        set_cursor(single.selected);
        anchor = cursor;
        scroll_to(cursor);
    }

    private void on_selection_changed(uint position, uint n_items) {
        update_rows();
        follow_selection();
    }

    private void on_items_changed(uint position, uint removed, uint added) {
        var n_items = _model.get_n_items();
        var was_empty = lengths.length == 0;

        var changed = new int[n_items];
        for (uint i = 0; i < n_items; i++) {
            if (i < position) {
                changed[i] = lengths[i];
            } else {
                changed[i] = i < position + added ? -1 : lengths[i - added + removed];
            }
        }
        lengths = changed;

        uint first_position;
        var first_is_header = locate_line(first_line, out first_position);
        var at_start = first_line == 0 && first_offset == 0;
        keep_headers(position, removed, added);

        var old = rows;
        rows = new GenericArray<ListItem>();
        foreach (var row in old) {
            if (row.is_header || (row.position >= position && row.position < position + removed)) {
                recycle(row);
                continue;
            }
            if (row.position >= position) row.assign(row.item, row.position - removed + added);
            row.line = line_of(row.position);
            rows.add(row);
        }

        var first_removed = first_position >= position && first_position < position + removed;
        // the rows of a list that is sorted are replaced where they are, and items added at the
        // start of a section go below its header
        var stays =
            (first_removed && first_position < position + added) ||
            (first_is_header &&
            first_position == position &&
            removed == 0 &&
            !starts_section(position + added));
        if (!stays) first_position = shifted(first_position, position, removed, added, n_items);
        first_line = line_of(first_position);
        if (first_is_header && starts_section(first_position)) first_line--;
        if (first_removed) first_offset = 0;
        // items added before the first one show when it is on screen
        if (at_start && removed == 0)
            first_line = 0;

        var anchored = anchor == cursor;
        anchor = shifted(anchor, position, removed, added, n_items);
        if (revealed != INVALID_LIST_POSITION) {
            revealed = n_items > 0
                ? shifted(revealed, position, removed, added, n_items)
                : INVALID_LIST_POSITION;
        }

        var cursor_removed = cursor >= position && cursor < position + removed;
        if (was_empty) {
            first_line = anchor = 0;
            set_cursor(0);
            follow_selection();
        } else if (cursor_removed) {
            var found = find_item(_model, cursor_item, position, added);
            set_cursor(
                found != INVALID_LIST_POSITION
                    ? found
                    : shifted(cursor, position, removed, added, n_items)
            );
            // where the item went when the list is sorted
            if (anchored)
                anchor = cursor;
            follow_selection();
        } else {
            set_cursor(shifted(cursor, position, removed, added, n_items));
        }
        queue_resize();
    }

    // updates the sections, whose headers keep their length while they are above the same item
    private void keep_headers(uint position, uint removed, uint added) {
        var old_sections = sections;
        var old_lengths = header_lengths;
        update_sections();
        header_lengths = new int[sections.length];
        for (int i = 0; i < header_lengths.length; i++) header_lengths[i] = -1;
        for (int i = 0; i < old_sections.length; i++) {
            var start = old_sections[i];
            if (start >= position && start < position + removed) continue;
            if (start >= position) start = start - removed + added;
            if (starts_section(start)) header_lengths[sections_until(start) - 1] = old_lengths[i];
        }
    }

    private void on_sections_changed(uint position, uint n_items) {
        uint first_position;
        var first_is_header = locate_line(first_line, out first_position);
        keep_headers(0, 0, 0);
        for (int i = rows.length - 1; i >= 0; i--) {
            if (rows[i].is_header) {
                recycle(rows.steal_index(i));
            } else {
                rows[i].line = line_of(rows[i].position);
            }
        }
        if (lengths.length > 0) {
            first_line = line_of(first_position);
            if (first_is_header && starts_section(first_position)) first_line--;
        }
        queue_resize();
    }

    // where an item is after a change, or the one closest to it when it was removed
    private static uint shifted(uint item, uint position, uint removed, uint added, uint n_items) {
        if (item >= position + removed) {
            item = item - removed + added;
        } else if (item >= position + added) {
            item = position + added;
        }
        return n_items > 0 ? uint.min(item, n_items - 1) : 0;
    }

    // false when there is nothing left to scroll, which leaves the event to a viewport around
    private bool scroll_by(int distance) {
        var from = int.min(scroll_position(), max_scroll());
        var target = (from + distance).clamp(0, max_scroll());
        if (target == from) return false;

        // not through `scroll_along()`, which is less exact among rows that were not shown yet
        scroll_delta += target - from;
        revealed = INVALID_LIST_POSITION;
        move_scroll(target);
        queue_resize();
        return true;
    }

    private void move_cursor(uint position, Modifiers modifiers) {
        set_cursor(position);
        scroll_to(position);
        if (CTRL in modifiers) return;
        select_to(position, SHIFT in modifiers);
    }

    private void move_back(Modifiers modifiers) {
        move_cursor(cursor > 0 ? cursor - 1 : 0, modifiers);
    }

    private void move_forward(Modifiers modifiers) {
        move_cursor(uint.min(cursor + 1, count() - 1), modifiers);
    }

    private void select_to(uint position, bool extend) {
        if (extend) {
            var first = uint.min(anchor, position);
            var last = uint.max(anchor, position);
            if (_model.select_range(first, last - first + 1, true)) return;
        }
        anchor = position;
        _model.select_item(position, true);
    }

    private void toggle(uint position) {
        anchor = position;
        if (_model.is_selected(position)) {
            _model.unselect_item(position);
        } else {
            _model.select_item(position, false);
        }
    }

    private uint page() {
        uint shown = 0;
        foreach (var row in rows) {
            if (!row.is_header && row.start >= 0 && row.start + row.length <= view_length())
                shown++;
        }
        // a row of the last page stays to keep one's place
        return shown > 2 ? shown - 1 : 1;
    }

    private bool on_key(KeyController controller, KeyEvent event) {
        // the keys it does not use, such as the arrow keys at the end of its text
        if (get_root()?.focus_widget is Editable)
            return false;
        if (count() == 0 || ALT in event.modifiers) return false;

        var last = count() - 1;
        switch (event.key) {
            case UP:
            case LEFT:
                if ((event.key == LEFT) != (_orientation == HORIZONTAL)) return false;
                move_back(event.modifiers);
                return true;
            case DOWN:
            case RIGHT:
                if ((event.key == RIGHT) != (_orientation == HORIZONTAL)) return false;
                move_forward(event.modifiers);
                return true;
            case PAGE_UP:
                move_cursor(cursor - uint.min(cursor, page()), event.modifiers);
                return true;
            case PAGE_DOWN:
                move_cursor(uint.min(cursor + page(), last), event.modifiers);
                return true;
            case HOME:
                move_cursor(0, event.modifiers);
                return true;
            case END:
                move_cursor(last, event.modifiers);
                return true;
            case ENTER:
                activate(cursor);
                return true;
            case CHARACTER:
                return on_character(event);
            default:
                return false;
        }
    }

    private bool on_character(KeyEvent event) {
        if (event.codepoint == ' ') {
            toggle(cursor);
            return true;
        }
        if (event.codepoint == 'a') return CTRL in event.modifiers && _model.select_all();

        var letter = ((unichar)event.codepoint).tolower();
        var modifiers = event.modifiers;
        // terminals without the kitty keyboard protocol only report shift as the uppercase letter
        if (letter != event.codepoint)
            modifiers |= SHIFT;
        if (letter == (_orientation == HORIZONTAL ? 'h' : 'k')) {
            move_back(modifiers);
            return true;
        }
        if (letter == (_orientation == HORIZONTAL ? 'l' : 'j')) {
            move_forward(modifiers);
            return true;
        }
        return false;
    }

    private bool on_click(ClickController controller, MouseEvent event, int x, int y) {
        grab_focus();

        int content_x, content_y, content_width, content_height;
        content_box(out content_x, out content_y, out content_width, out content_height);
        var offset = _orientation == HORIZONTAL ? x - content_x : y - content_y;
        var position = INVALID_LIST_POSITION;
        foreach (var row in rows) {
            if (!row.is_header && offset >= row.start && offset < row.start + row.length)
                position = row.position;
        }

        var time = GLib.get_monotonic_time();
        var repeated = position == clicked && time - click_time < TextEditor.MULTI_CLICK_TIME;
        click_time = time;
        // a third click is not another double click
        clicked = repeated ? INVALID_LIST_POSITION : position;
        if (position == INVALID_LIST_POSITION) return true;

        set_cursor(position);
        // what is under the pointer does not move for a header
        reveal_item(position, false);
        if (CTRL in event.modifiers) {
            toggle(position);
        } else {
            select_to(position, SHIFT in event.modifiers);
            if (repeated) activate(position);
        }
        return true;
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        var n_items = count();
        // as many as can be on screen, which are all of them in a list short enough to fit
        if (!sampled && n_items > 0) {
            sampled = true;
            var terminal = get_terminal();
            var shown = _orientation == HORIZONTAL ? terminal?.columns : terminal?.rows;
            var end = uint.min(count_lines(), first_line + (shown ?? 1));
            for (uint i = first_line; i < end; i++) realize(i);
        }

        var limit = orientation == HORIZONTAL ? max_content_width : max_content_height;
        if (orientation != _orientation) {
            foreach (var row in rows) {
                int row_minimum = 0, row_natural = 0;
                // the height of a row depends on its width, but not the other way around
                var row_length = -1;
                if (_orientation == HORIZONTAL)
                    row.child?.measure(HORIZONTAL, -1, out row_minimum, out row_length);
                row.child?.measure(orientation, row_length, out row_minimum, out row_natural);
                minimum_cross = int.max(minimum_cross, row_minimum);
                natural_cross = int.max(natural_cross, row_natural);
            }
            natural = limit >= 0 ? int.min(natural_cross, limit) : natural_cross;
            minimum = int.min(minimum_cross, natural);
            return;
        }

        minimum = int.min(1, (int)n_items);
        if (n_items == 0) {
            natural = 0;
        } else if (for_size == lengths_cross && for_size >= 0) {
            natural = measured_total = total_length();
        } else {
            int sum = 0, n = 0, header_sum = 0, n_headers = 0;
            foreach (var row in rows) {
                int row_minimum = 0, row_natural = 0;
                row.child?.measure(orientation, for_size, out row_minimum, out row_natural);
                row_natural = int.max(1, row_natural);
                if (row.is_header) {
                    header_sum += row_natural;
                    n_headers++;
                } else {
                    sum += row_natural;
                    n++;
                }
            }
            natural =
                scaled(sum, n, lengths.length, estimate) +
                scaled(header_sum, n_headers, sections.length, header_estimate);
        }
        if (limit >= 0) natural = int.min(natural, limit);
        minimum = int.min(minimum, natural);
    }

    // the length of `total` rows when `n` of them are `sum` long
    private static int scaled(int sum, int n, int total, int estimate) {
        return n > 0 ? (int)((int64)sum * total / n) : total * int.max(1, estimate);
    }

    // moves `first_line` back while there is space before it
    private void fill_above() {
        while (first_offset < 0 && first_line > 0) {
            first_line--;
            first_offset += realize(first_line).length;
        }
        first_offset = int.max(0, first_offset);
    }

    private void apply_scroll() {
        if (scroll_target >= 0) {
            first_line = 0;
            first_offset = scroll_target;
            while (first_line < count_lines() - 1 && first_offset >= length_at(first_line))
                first_offset -= length_at(first_line++);
        }
        first_offset += scroll_delta;
        scroll_target = -1;
        scroll_delta = 0;
    }

    private void reveal(uint position, int length) {
        var line = line_of(position);
        var row_length = realize(line).length;
        var first = line;
        if (reveal_header && starts_section(position)) {
            var with_header = row_length + realize(line - 1).length;
            if (with_header <= length) first--;
        }
        if (first < first_line || (first == first_line && first_offset > 0)) {
            first_line = first;
            first_offset = 0;
            return;
        }

        var start = -first_offset;
        var i = first_line;
        while (i < line && start < length) start += realize(i++).length;
        if (i == line && start + row_length <= length) return;

        first_line = line;
        // the start of a row that is too long
        first_offset = int.min(0, row_length - length);
        fill_above();
    }

    protected override void allocate_content(int width, int height) {
        var printing = is_printing();
        var n_lines = count_lines();
        var length = _orientation == HORIZONTAL ? width : height;
        var cross = _orientation == HORIZONTAL ? height : width;
        if (n_lines == 0) {
            drop_rows();
            if (!printing) {
                scroll_state.resize(width, height);
                scroll_state.limit(0, 0);
                scroll_state.move_x(0);
                scroll_state.move_y(0);
            }
            return;
        }

        if (cross != lengths_cross) forget_lengths(cross);
        // what they show may have changed
        foreach (var row in rows)
            measure_row(row);
        update_estimates();

        var old_first_line = first_line;
        var old_first_offset = first_offset;
        // not when printed at another size, which is not where the user scrolled to
        if (!printing) {
            var cursor_shown = false;
            foreach (var row in rows)
                cursor_shown = cursor_shown || (!row.is_header && row.position == cursor);
            var resized = length != view_length() && view_length() > 0;
            if (resized && cursor_shown && revealed == INVALID_LIST_POSITION) {
                revealed = cursor;
                reveal_header = false;
            }
            apply_scroll();
        }

        fill_above();
        while (first_line < n_lines - 1 && first_offset >= realize(first_line).length)
            first_offset -= realize(first_line++).length;
        if (revealed != INVALID_LIST_POSITION && !printing) {
            reveal(revealed, length);
            revealed = INVALID_LIST_POSITION;
        }

        var filled = -first_offset;
        for (uint i = first_line; i < n_lines && filled < length; i++) filled += realize(i).length;
        if (filled < length) {
            first_offset -= length - filled;
            fill_above();
        }

        var start = -first_offset;
        var end = first_line;
        while (end < n_lines && start < length) {
            var row = realize(end++);
            row.start = start;
            if (_orientation == HORIZONTAL) {
                row.child?.allocate(start, 0, row.length, height);
            } else {
                row.child?.allocate(0, start, width, row.length);
            }
            start += row.length;
        }

        for (int i = rows.length - 1; i >= 0; i--) {
            if (rows[i].line < first_line || rows[i].line >= end) recycle(rows.steal_index(i));
        }
        trim_pools(rows.length);
        update_estimates();

        if (printing) {
            first_line = old_first_line;
            first_offset = old_first_offset;
            return;
        }

        var total = total_length();
        scroll_state.resize(width, height);
        var max = int.max(0, total - length);
        var position = length_until(first_line) + first_offset;
        if (_orientation == HORIZONTAL) {
            scroll_state.limit(max, 0);
            scroll_state.move_x(position);
            scroll_state.move_y(0);
        } else {
            scroll_state.limit(0, max);
            scroll_state.move_x(0);
            scroll_state.move_y(position);
        }
        // the natural length was measured with other lengths for some of the rows
        if (total != measured_total && measured_total >= 0)
            queue_resize();
        measured_total = total;
    }

    public override void dispose() {
        if (_model != null) {
            _model.items_changed.disconnect(on_items_changed);
            _model.selection_changed.disconnect(on_selection_changed);
            var sections_model = _model as SectionModel;
            if (sections_model != null)
                sections_model.sections_changed.disconnect(on_sections_changed);
        }
        _model = null;
        // without the signals of the factory, whose handlers GJS cannot run during garbage
        // collection
        foreach (var list in new GenericArray<ListItem>[] { rows, pool, header_pool }) {
            foreach (var row in list) row.view = null;
        }
        rows = new GenericArray<ListItem>();
        pool = new GenericArray<ListItem>();
        header_pool = new GenericArray<ListItem>();
        base.dispose();
    }
}
