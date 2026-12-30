namespace Glyph {
    /**
     * The position of an item that is not in the list.
     */
    // not `uint.MAX`, valac leaves constants without a literal value out of the GIR
    public const uint INVALID_LIST_POSITION = 4294967295u;
}

/**
 * A list that tracks which of its items are selected, for a [class@ListView]. These
 * add a selection to another list and keep its sections if it is a
 * [iface@SectionModel]:
 *
 *  - [class@NoSelection]: nothing can be selected
 *  - [class@SingleSelection]: at most one item
 *  - [class@MultiSelection]: any number of items
 *
 * The methods changing the selection return whether the model supports the change,
 * even if the selection stays the same.
 */
public interface Glyph.SelectionModel : Object, ListModel {
    /**
     * Emitted when the selection of the `n_items` items from `position` on may have
     * changed. When items are added or removed only
     * [signal@Gio.ListModel::items-changed] is emitted.
     */
    public signal void selection_changed(uint position, uint n_items);

    public abstract bool is_selected(uint position);

    /**
     * The positions of the selected items in ascending order.
     */
    public abstract uint[] get_selection();

    /**
     * Selects an item. With `unselect_rest` all others are unselected.
     */
    public virtual bool select_item(uint position, bool unselect_rest) {
        return false;
    }

    public virtual bool unselect_item(uint position) {
        return false;
    }

    /**
     * Selects `n_items` items from `position` on. With `unselect_rest` all others are
     * unselected.
     */
    public virtual bool select_range(uint position, uint n_items, bool unselect_rest) {
        return false;
    }

    public virtual bool select_all() {
        return false;
    }

    public virtual bool unselect_all() {
        return false;
    }
}

/**
 * A list whose items cannot be selected.
 */
public class Glyph.NoSelection : Object, ListModel, SelectionModel, SectionModel {
    private ListModel? _model;

    /**
     * The list to wrap.
     */
    [CCode (notify=false)]
    public ListModel? model {
        get { return _model; }
        set {
            if (_model == value) return;

            var removed = get_n_items();
            disconnect_model();
            _model = value;
            if (_model != null) _model.items_changed.connect(on_items_changed);
            var sections = _model as SectionModel;
            if (sections != null) sections.sections_changed.connect(on_sections_changed);
            on_items_changed(0, removed, get_n_items());
            notify_property("model");
        }
    }

    public NoSelection(ListModel? model = null) {
        Object(model: model);
    }

    private void disconnect_model() {
        if (_model != null) _model.items_changed.disconnect(on_items_changed);
        var sections = _model as SectionModel;
        if (sections != null) sections.sections_changed.disconnect(on_sections_changed);
    }

    private void on_sections_changed(uint position, uint n_items) {
        sections_changed(position, n_items);
    }

    private void on_items_changed(uint position, uint removed, uint added) {
        items_changed(position, removed, added);
    }

    public Type get_item_type() {
        return _model?.get_item_type() ?? typeof(Object);
    }

    public uint get_n_items() {
        return _model?.get_n_items() ?? 0;
    }

    public Object? get_item(uint position) {
        return _model?.get_item(position);
    }

    public void get_section(uint position, out uint start, out uint end) {
        get_model_section(_model, position, out start, out end);
    }

    public bool is_selected(uint position) {
        return false;
    }

    public uint[] get_selection() {
        return {};
    }

    public override void dispose() {
        disconnect_model();
        _model = null;
        base.dispose();
    }
}

/**
 * A list with at most one selected item. The item stays selected when its position
 * changes.
 */
public class Glyph.SingleSelection : Object, ListModel, SelectionModel, SectionModel {
    private ListModel? _model;
    private uint _selected = INVALID_LIST_POSITION;
    private Object? _selected_item;
    private bool item_changed = false;
    private bool position_changed = false;

    /**
     * The list to add a selection to.
     */
    [CCode (notify=false)]
    public ListModel? model {
        get { return _model; }
        set {
            if (_model == value) return;

            var removed = get_n_items();
            disconnect_model();
            _model = value;
            if (_model != null) _model.items_changed.connect(on_items_changed);
            var sections = _model as SectionModel;
            if (sections != null) sections.sections_changed.connect(on_sections_changed);
            on_items_changed(0, removed, get_n_items());
            notify_property("model");
        }
    }

    /**
     * Whether to keep an item selected while the list has any. When the selected item is
     * removed, the item taking its place is selected.
     */
    public bool autoselect { get; set; default = true; }

    /**
     * Whether the user can unselect the item.
     */
    public bool can_unselect { get; set; default = false; }

    /**
     * The position of the selected item, `INVALID_LIST_POSITION` for none.
     */
    [CCode (notify=false)]
    public uint selected {
        get { return _selected; }
        set {
            var position = value < get_n_items() ? value : INVALID_LIST_POSITION;
            if (position == INVALID_LIST_POSITION && autoselect && get_n_items() > 0) return;
            if (position == _selected) return;

            var old = _selected;
            move_to(position);
            notify_changes();

            var first = uint.min(old, position);
            var last = uint.max(old, position);
            if (last == INVALID_LIST_POSITION) last = first;
            selection_changed(first, last - first + 1);
        }
    }

    public Object? selected_item {
        get { return _selected_item; }
    }

    public SingleSelection(ListModel? model = null) {
        Object(model: model);
    }

    construct {
        notify["autoselect"].connect(() => {
            if (autoselect && _selected == INVALID_LIST_POSITION) selected = 0;
        });
    }

    private void disconnect_model() {
        if (_model != null) _model.items_changed.disconnect(on_items_changed);
        var sections = _model as SectionModel;
        if (sections != null) sections.sections_changed.disconnect(on_sections_changed);
    }

    private void on_sections_changed(uint position, uint n_items) {
        sections_changed(position, n_items);
    }

    private void on_items_changed(uint position, uint removed, uint added) {
        var item = _selected_item;
        // before passing it on, so handlers see a selection that fits the items
        update_selection(position, removed, added);
        items_changed(position, removed, added);
        notify_changes();

        // an item that was there before is selected in place of the one removed
        var kept =
            _selected != INVALID_LIST_POSITION &&
            (_selected < position || _selected >= position + added);
        if (kept && _selected_item != item) selection_changed(_selected, 1);
    }

    public Type get_item_type() {
        return _model?.get_item_type() ?? typeof(Object);
    }

    public uint get_n_items() {
        return _model?.get_n_items() ?? 0;
    }

    public Object? get_item(uint position) {
        return _model?.get_item(position);
    }

    public void get_section(uint position, out uint start, out uint end) {
        get_model_section(_model, position, out start, out end);
    }

    private void move_to(uint position) {
        var item = position == INVALID_LIST_POSITION ? null : get_item(position);
        position_changed = position_changed || position != _selected;
        item_changed = item_changed || item != _selected_item;
        _selected = position;
        _selected_item = item;
    }

    private void update_selection(uint position, uint removed, uint added) {
        var n_items = get_n_items();
        var target = _selected;
        if (_selected == INVALID_LIST_POSITION) {
            if (autoselect && n_items > 0) target = 0;
        } else if (_selected >= position + removed) {
            target = _selected - removed + added;
        } else if (_selected >= position) {
            // sorting a list removes and adds all of its items
            target = find_item(this, _selected_item, position, added);
            if (target == INVALID_LIST_POSITION && autoselect && n_items > 0)
                target = uint.min(_selected, n_items - 1);
        }
        move_to(target);
    }

    private void notify_changes() {
        var notify_position = position_changed;
        var notify_item = item_changed;
        position_changed = item_changed = false;
        if (notify_position) notify_property("selected");
        if (notify_item) notify_property("selected-item");
    }

    public bool is_selected(uint position) {
        return position == _selected && position != INVALID_LIST_POSITION;
    }

    public uint[] get_selection() {
        if (_selected == INVALID_LIST_POSITION) return {};
        return { _selected };
    }

    public bool select_item(uint position, bool unselect_rest) {
        if (position >= get_n_items()) return false;
        selected = position;
        return true;
    }

    public bool unselect_item(uint position) {
        if (!can_unselect || autoselect) return false;
        if (is_selected(position)) selected = INVALID_LIST_POSITION;
        return true;
    }

    public bool unselect_all() {
        return unselect_item(_selected);
    }

    public override void dispose() {
        disconnect_model();
        _model = null;
        base.dispose();
    }
}

/**
 * A list with any number of selected items. Items stay selected when their position
 * changes.
 */
public class Glyph.MultiSelection : Object, ListModel, SelectionModel, SectionModel {
    private ListModel? _model;
    // the item at each position that is selected, null at the others
    private Object?[] picked = {};

    /**
     * The list to add a selection to.
     */
    [CCode (notify=false)]
    public ListModel? model {
        get { return _model; }
        set {
            if (_model == value) return;

            var removed = get_n_items();
            disconnect_model();
            _model = value;
            if (_model != null) _model.items_changed.connect(on_items_changed);
            var sections = _model as SectionModel;
            if (sections != null) sections.sections_changed.connect(on_sections_changed);
            on_items_changed(0, removed, get_n_items());
            notify_property("model");
        }
    }

    public MultiSelection(ListModel? model = null) {
        Object(model: model);
    }

    private void disconnect_model() {
        if (_model != null) _model.items_changed.disconnect(on_items_changed);
        var sections = _model as SectionModel;
        if (sections != null) sections.sections_changed.disconnect(on_sections_changed);
    }

    private void on_sections_changed(uint position, uint n_items) {
        sections_changed(position, n_items);
    }

    private void on_items_changed(uint position, uint removed, uint added) {
        // before passing it on, so handlers see a selection that fits the items
        update_selection(position, removed, added);
        items_changed(position, removed, added);
    }

    public Type get_item_type() {
        return _model?.get_item_type() ?? typeof(Object);
    }

    public uint get_n_items() {
        return _model?.get_n_items() ?? 0;
    }

    public Object? get_item(uint position) {
        return _model?.get_item(position);
    }

    public void get_section(uint position, out uint start, out uint end) {
        get_model_section(_model, position, out start, out end);
    }

    private void update_selection(uint position, uint removed, uint added) {
        // sorting a list removes and adds all of its items
        var moved = new GenericSet<Object>(direct_hash, direct_equal);
        for (uint i = position; i < position + removed; i++) {
            if (picked[i] != null) moved.add(picked[i]);
        }

        var result = new Object?[picked.length - removed + added];
        for (uint i = 0; i < position; i++) result[i] = picked[i];
        for (uint i = position; i < position + added && moved.length > 0; i++) {
            var item = get_item(i);
            if (moved.contains(item)) result[i] = item;
        }
        for (uint i = position + removed; i < picked.length; i++)
            result[i - removed + added] = picked[i];
        picked = result;
    }

    private void change(uint position, uint n_items, bool select, bool unselect_rest) {
        var first = INVALID_LIST_POSITION;
        uint last = 0;
        for (uint i = 0; i < picked.length; i++) {
            var inside = i >= position && i - position < n_items;
            if (!inside && !unselect_rest) continue;
            var selected = inside && select;
            if (selected == (picked[i] != null)) continue;

            picked[i] = selected ? get_item(i) : null;
            first = uint.min(first, i);
            last = i;
        }
        if (first != INVALID_LIST_POSITION) selection_changed(first, last - first + 1);
    }

    public bool is_selected(uint position) {
        return position < picked.length && picked[position] != null;
    }

    public uint[] get_selection() {
        uint[] positions = {};
        for (uint i = 0; i < picked.length; i++) {
            if (picked[i] != null) positions += i;
        }
        return positions;
    }

    public bool select_item(uint position, bool unselect_rest) {
        change(position, 1, true, unselect_rest);
        return true;
    }

    public bool unselect_item(uint position) {
        change(position, 1, false, false);
        return true;
    }

    public bool select_range(uint position, uint n_items, bool unselect_rest) {
        change(position, n_items, true, unselect_rest);
        return true;
    }

    public bool select_all() {
        change(0, picked.length, true, false);
        return true;
    }

    public bool unselect_all() {
        change(0, picked.length, false, false);
        return true;
    }

    public override void dispose() {
        disconnect_model();
        _model = null;
        base.dispose();
    }
}

namespace Glyph {
    internal void get_model_section(ListModel? model, uint position, out uint start, out uint end) {
        var sections = model as SectionModel;
        if (sections != null) {
            sections.get_section(position, out start, out end);
            return;
        }
        get_only_section(model?.get_n_items() ?? 0, position, out start, out end);
    }

    // of a list that is not divided into sections
    internal void get_only_section(uint n_items, uint position, out uint start, out uint end) {
        start = position < n_items ? 0 : n_items;
        end = position < n_items ? n_items : INVALID_LIST_POSITION;
    }

    // among the `n_items` items from `position` on
    internal uint find_item(ListModel model, Object? item, uint position, uint n_items) {
        for (uint i = position; i < position + n_items && item != null; i++) {
            if (model.get_item(i) == item) return i;
        }
        return INVALID_LIST_POSITION;
    }
}
