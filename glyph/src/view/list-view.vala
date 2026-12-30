/**
 * A scrolling list with a row for each item of a [iface@Gio.ListModel]. Only the rows
 * on screen have widgets, so the model can be of any length. The
 * [property@ListView:factory] creates them.
 *
 * Set a [property@ListView:header-factory] to show a header above each section of
 * the model.
 *
 * The view is as tall as its rows unless there is less space. Set a
 * [property@ListView:max-content-height] inside of a [class@Viewport], where the
 * view would otherwise create a widget for each item.
 *
 * Keybindings:
 *
 *  - Up, Down: moves the cursor by an item and selects it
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
public class Glyph.ListView : Container, Scrollable {
    private const int WHEEL_STEP = 3;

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

    // of every item and header in a view `heights_width` wide, -1 for those that were not shown yet
    private int[] heights = {};
    private int[] header_heights = {};
    private int heights_width = -1;
    // these stand in for the heights not known, 0 before there are any. They do not change while
    // scrolling, which would move `scroll_y`.
    private int estimate = 0;
    private int header_estimate = 0;
    private int measured_total = -1;

    // whether there were rows to measure the width of
    private bool sampled = false;
    // of the widest row so far, so the view does not change its size while scrolling
    private int minimum_width = 0;
    private int natural_width = 0;

    // the first line on screen and how many cells of it are not. The scroll position follows from
    // it, so it stays in place when the rows before turn out to be of another height.
    private uint top = 0;
    private int top_offset = 0;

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

            top = anchor = 0;
            top_offset = 0;
            scroll_target = -1;
            scroll_delta = 0;
            revealed = INVALID_LIST_POSITION;
            reset_heights();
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
            reset_heights();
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
            locate_line(top, out position);
            reset_heights();
            // but the first header shows when nothing is scrolled
            if (top > 0 || top_offset > 0)
                top = line_of(position);
            queue_resize();
            notify_property("header-factory");
        }
    }

    /**
     * The maximum natural height in cells without border and padding, -1 for no limit.
     */
    public int max_content_height { get; set; default = -1; }

    /**
     * Always 0, since rows are as wide as the view.
     */
    [CCode (notify=false)]
    public int scroll_x {
        get { return 0; }
        set {}
    }

    /**
     * The first row of cells shown. The height of items that have not been on screen is
     * an estimate, so this can change when they are shown.
     */
    [CCode (notify=false)]
    public int scroll_y {
        get { return scroll_state.y; }
        set {
            var target = int.max(0, value);
            if (!scroll_state.move_y(target)) return;
            scroll_target = target;
            scroll_delta = 0;
            revealed = INVALID_LIST_POSITION;
            queue_resize();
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
        wheel.scroll.connect((dx, dy) => scroll_by(dy * WHEEL_STEP));
        add_controller(wheel);

        notify["has-focus"].connect(update_rows);
        notify["max-content-height"].connect(() => queue_resize());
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

    // the row of a line, with its current height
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
        row.child?.measure(VERTICAL, heights_width, out minimum, out natural);
        // without a height every row after it would be on screen as well
        natural = int.max(1, natural);
        row.height = natural;
        if (heights_width < 0) return;
        if (row.is_header) {
            header_heights[sections_until(row.position) - 1] = natural;
        } else {
            heights[row.position] = natural;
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

    private void reset_heights() {
        update_sections();
        uint n_items = _model?.get_n_items() ?? 0;
        heights = new int[n_items];
        header_heights = new int[sections.length];
        forget_heights(-1);
        sampled = false;
        minimum_width = natural_width = 0;
    }

    private void forget_heights(int width) {
        for (int i = 0; i < heights.length; i++) heights[i] = -1;
        for (int i = 0; i < header_heights.length; i++) header_heights[i] = -1;
        heights_width = width;
        estimate = header_estimate = 0;
    }

    private int average_height(bool headers) {
        var sum = 0;
        var n = 0;
        foreach (var row in rows) {
            if (row.is_header != headers) continue;
            sum += row.height;
            n++;
        }
        return n > 0 ? int.max(1, (sum + n / 2) / n) : 0;
    }

    private void update_estimates() {
        if (estimate == 0) estimate = average_height(false);
        if (header_estimate == 0) header_estimate = average_height(true);
    }

    private static int known(int height, int estimate) {
        return height >= 0 ? height : int.max(1, estimate);
    }

    private int height_at(uint line) {
        uint position;
        return locate_line(line, out position)
            ? known(header_heights[sections_until(position) - 1], header_estimate)
            : known(heights[position], estimate);
    }

    // of all lines before `line`
    private int height_until(uint line) {
        var n_items = heights.length;
        var n_headers = sections.length;
        if (line < count_lines()) {
            uint position;
            var is_header = locate_line(line, out position);
            n_items = (int)position;
            n_headers = (int)sections_until(position) - (is_header ? 1 : 0);
        }

        var height = 0;
        for (int i = 0; i < n_items; i++) height += known(heights[i], estimate);
        for (int i = 0; i < n_headers; i++) height += known(header_heights[i], header_estimate);
        return height;
    }

    private int total_height() {
        return height_until(count_lines());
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
        var was_empty = heights.length == 0;

        var changed = new int[n_items];
        for (uint i = 0; i < n_items; i++) {
            if (i < position) {
                changed[i] = heights[i];
            } else {
                changed[i] = i < position + added ? -1 : heights[i - added + removed];
            }
        }
        heights = changed;

        uint top_position;
        var top_is_header = locate_line(top, out top_position);
        var at_start = top == 0 && top_offset == 0;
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

        var top_removed = top_position >= position && top_position < position + removed;
        // the rows of a list that is sorted are replaced where they are, and items added at the
        // start of a section go below its header
        var stays =
            (top_removed && top_position < position + added) ||
            (top_is_header &&
            top_position == position &&
            removed == 0 &&
            !starts_section(position + added));
        if (!stays) top_position = shifted(top_position, position, removed, added, n_items);
        top = line_of(top_position);
        if (top_is_header && starts_section(top_position)) top--;
        if (top_removed) top_offset = 0;
        // items added before the first one show when it is on screen
        if (at_start && removed == 0)
            top = 0;

        var anchored = anchor == cursor;
        anchor = shifted(anchor, position, removed, added, n_items);
        if (revealed != INVALID_LIST_POSITION) {
            revealed = n_items > 0
                ? shifted(revealed, position, removed, added, n_items)
                : INVALID_LIST_POSITION;
        }

        var cursor_removed = cursor >= position && cursor < position + removed;
        if (was_empty) {
            top = anchor = 0;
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

    // updates the sections, whose headers keep their height while they are above the same item
    private void keep_headers(uint position, uint removed, uint added) {
        var old_sections = sections;
        var old_heights = header_heights;
        update_sections();
        header_heights = new int[sections.length];
        for (int i = 0; i < header_heights.length; i++) header_heights[i] = -1;
        for (int i = 0; i < old_sections.length; i++) {
            var start = old_sections[i];
            if (start >= position && start < position + removed) continue;
            if (start >= position) start = start - removed + added;
            if (starts_section(start)) header_heights[sections_until(start) - 1] = old_heights[i];
        }
    }

    private void on_sections_changed(uint position, uint n_items) {
        uint top_position;
        var top_is_header = locate_line(top, out top_position);
        keep_headers(0, 0, 0);
        for (int i = rows.length - 1; i >= 0; i--) {
            if (rows[i].is_header) {
                recycle(rows.steal_index(i));
            } else {
                rows[i].line = line_of(rows[i].position);
            }
        }
        if (heights.length > 0) {
            top = line_of(top_position);
            if (top_is_header && starts_section(top_position)) top--;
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
    private bool scroll_by(int dy) {
        int x, y;
        if (!scroll_state.step(0, dy, out x, out y)) return false;

        // not through `scroll_y`, which is less exact among rows that were not shown yet
        scroll_delta += y - int.min(scroll_y, max_scroll_y);
        revealed = INVALID_LIST_POSITION;
        scroll_state.move_y(y);
        queue_resize();
        return true;
    }

    private void move_cursor(uint position, Modifiers modifiers) {
        set_cursor(position);
        scroll_to(position);
        if (CTRL in modifiers) return;
        select_to(position, SHIFT in modifiers);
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
            if (!row.is_header && row.top >= 0 && row.top + row.height <= view_height) shown++;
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
                move_cursor(cursor > 0 ? cursor - 1 : 0, event.modifiers);
                return true;
            case DOWN:
                move_cursor(uint.min(cursor + 1, last), event.modifiers);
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
                if (event.codepoint == ' ') {
                    toggle(cursor);
                    return true;
                }
                return (event.codepoint == 'a' && CTRL in event.modifiers && _model.select_all());
            default:
                return false;
        }
    }

    private bool on_click(ClickController controller, MouseEvent event, int x, int y) {
        grab_focus();

        int content_x, content_y, content_width, content_height;
        content_box(out content_x, out content_y, out content_width, out content_height);
        var row_y = y - content_y;
        var position = INVALID_LIST_POSITION;
        foreach (var row in rows) {
            if (!row.is_header && row_y >= row.top && row_y < row.top + row.height)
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
            var limit = get_terminal()?.rows ?? 1;
            var end = uint.min(count_lines(), top + limit);
            for (uint i = top; i < end; i++) realize(i);
        }

        if (orientation == HORIZONTAL) {
            foreach (var row in rows) {
                int row_minimum = 0, row_natural = 0;
                row.child?.measure(orientation, -1, out row_minimum, out row_natural);
                minimum_width = int.max(minimum_width, row_minimum);
                natural_width = int.max(natural_width, row_natural);
            }
            minimum = minimum_width;
            natural = natural_width;
            return;
        }

        minimum = int.min(1, (int)n_items);
        if (n_items == 0) {
            natural = 0;
        } else if (for_size == heights_width && for_size >= 0) {
            natural = measured_total = total_height();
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
                scaled(sum, n, heights.length, estimate) +
                scaled(header_sum, n_headers, sections.length, header_estimate);
        }
        if (max_content_height >= 0) natural = int.min(natural, max_content_height);
        minimum = int.min(minimum, natural);
    }

    // the height of `total` rows when `n` of them are `sum` tall
    private static int scaled(int sum, int n, int total, int estimate) {
        return n > 0 ? (int)((int64)sum * total / n) : total * int.max(1, estimate);
    }

    // moves `top` up while there is space above it
    private void fill_above() {
        while (top_offset < 0 && top > 0) {
            top--;
            top_offset += realize(top).height;
        }
        top_offset = int.max(0, top_offset);
    }

    private void apply_scroll() {
        if (scroll_target >= 0) {
            top = 0;
            top_offset = scroll_target;
            while (top < count_lines() - 1 && top_offset >= height_at(top))
                top_offset -= height_at(top++);
        }
        top_offset += scroll_delta;
        scroll_target = -1;
        scroll_delta = 0;
    }

    private void reveal(uint position, int height) {
        var line = line_of(position);
        var row_height = realize(line).height;
        var first = line;
        if (reveal_header && starts_section(position)) {
            var with_header = row_height + realize(line - 1).height;
            if (with_header <= height) first--;
        }
        if (first < top || (first == top && top_offset > 0)) {
            top = first;
            top_offset = 0;
            return;
        }

        var y = -top_offset;
        var i = top;
        while (i < line && y < height) y += realize(i++).height;
        if (i == line && y + row_height <= height) return;

        top = line;
        // the start of a row that is too tall
        top_offset = int.min(0, row_height - height);
        fill_above();
    }

    protected override void allocate_content(int width, int height) {
        var printing = is_printing();
        var n_lines = count_lines();
        if (n_lines == 0) {
            drop_rows();
            if (!printing) {
                scroll_state.resize(width, height);
                scroll_state.limit(0, 0);
                scroll_state.move_y(0);
            }
            return;
        }

        if (width != heights_width) forget_heights(width);
        // what they show may have changed
        foreach (var row in rows)
            measure_row(row);
        update_estimates();

        var old_top = top;
        var old_top_offset = top_offset;
        // not when printed at another size, which is not where the user scrolled to
        if (!printing) {
            var cursor_shown = false;
            foreach (var row in rows)
                cursor_shown = cursor_shown || (!row.is_header && row.position == cursor);
            var resized = height != view_height && view_height > 0;
            if (resized && cursor_shown && revealed == INVALID_LIST_POSITION) {
                revealed = cursor;
                reveal_header = false;
            }
            apply_scroll();
        }

        fill_above();
        while (top < n_lines - 1 && top_offset >= realize(top).height)
            top_offset -= realize(top++).height;
        if (revealed != INVALID_LIST_POSITION && !printing) {
            reveal(revealed, height);
            revealed = INVALID_LIST_POSITION;
        }

        var bottom = -top_offset;
        for (uint i = top; i < n_lines && bottom < height; i++) bottom += realize(i).height;
        if (bottom < height) {
            top_offset -= height - bottom;
            fill_above();
        }

        var y = -top_offset;
        var end = top;
        while (end < n_lines && y < height) {
            var row = realize(end++);
            row.top = y;
            row.child?.allocate(0, y, width, row.height);
            y += row.height;
        }

        for (int i = rows.length - 1; i >= 0; i--) {
            if (rows[i].line < top || rows[i].line >= end) recycle(rows.steal_index(i));
        }
        trim_pools(rows.length);
        update_estimates();

        if (printing) {
            top = old_top;
            top_offset = old_top_offset;
            return;
        }

        var total = total_height();
        scroll_state.resize(width, height);
        scroll_state.limit(0, int.max(0, total - height));
        scroll_state.move_y(height_until(top) + top_offset);
        // the natural height was measured with other heights for some of the rows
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
