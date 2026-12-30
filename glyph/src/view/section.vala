/**
 * A list with its items grouped into sections. A [class@ListView] can show a header
 * above each of them, see [property@ListView:header-factory].
 */
public interface Glyph.SectionModel : Object, ListModel {
    /**
     * Emitted when the sections of the `n_items` items from `position` on may have
     * changed while the items stayed the same. When items are added or removed only
     * [signal@Gio.ListModel::items-changed] is emitted, even if sections around them
     * change.
     */
    public signal void sections_changed(uint position, uint n_items);

    /**
     * The section of the item at `position`. `start` is the position of its first item
     * and `end` the one after its last item.
     */
    public abstract void get_section(uint position, out uint start, out uint end);
}

/**
 * Joins the items of a list of lists. Each list that is not empty is a section.
 */
public class Glyph.FlattenListModel : Object, ListModel, SectionModel {
    private class Part {
        public unowned FlattenListModel owner;
        public ListModel list;
        public ulong handler;
        // in the joined list
        public uint start;
        public uint n_items;

        public void on_changed(uint position, uint removed, uint added) {
            owner.on_list_changed(this, position, removed, added);
        }
    }

    private ListModel? _model;
    private GenericArray<Part> parts = new GenericArray<Part>();
    private uint n_items = 0;

    /**
     * The list of [iface@Gio.ListModel] objects.
     */
    [CCode (notify=false)]
    public ListModel? model {
        get { return _model; }
        set {
            if (_model == value) return;

            var removed = _model?.get_n_items() ?? 0;
            if (_model != null) _model.items_changed.disconnect(on_lists_changed);
            _model = value;
            if (_model != null) _model.items_changed.connect(on_lists_changed);
            on_lists_changed(0, removed, _model?.get_n_items() ?? 0);
            notify_property("model");
        }
    }

    public FlattenListModel(ListModel? model = null) {
        Object(model: model);
    }

    private void on_lists_changed(uint position, uint removed, uint added) {
        var start = position < parts.length ? parts[position].start : n_items;
        uint removed_items = 0;
        for (uint i = 0; i < removed; i++) {
            var part = parts[position];
            part.list.disconnect(part.handler);
            removed_items += part.n_items;
            parts.remove_index(position);
        }

        uint added_items = 0;
        for (uint i = position; i < position + added; i++) {
            var part = new Part();
            part.list = (ListModel)_model.get_item(i);
            part.n_items = part.list.get_n_items();
            added_items += part.n_items;
            part.owner = this;
            // of the part and not a closure, which would keep the model alive as long as the list
            part.handler = part.list.items_changed.connect(part.on_changed);
            parts.insert((int)i, part);
        }

        update_starts();
        if (removed_items > 0 || added_items > 0) items_changed(start, removed_items, added_items);
    }

    private void on_list_changed(Part part, uint position, uint removed, uint added) {
        part.n_items = part.n_items - removed + added;
        update_starts();
        items_changed(part.start + position, removed, added);
    }

    private void update_starts() {
        n_items = 0;
        foreach (var part in parts) {
            part.start = n_items;
            n_items += part.n_items;
        }
    }

    private Part? part_at(uint position) {
        if (position >= n_items) return null;

        // the last one that starts at or before `position`, which the empty ones do not
        var low = 0;
        var high = parts.length - 1;
        while (low < high) {
            var middle = (low + high + 1) / 2;
            if (parts[middle].start <= position) {
                low = middle;
            } else {
                high = middle - 1;
            }
        }
        while (parts[low].n_items == 0) low--;
        return parts[low];
    }

    /**
     * The list the item at `position` comes from, null if there is no such item.
     */
    public ListModel? get_model_for_item(uint position) {
        return part_at(position)?.list;
    }

    public void get_section(uint position, out uint start, out uint end) {
        var part = part_at(position);
        start = part?.start ?? n_items;
        end = part != null ? part.start + part.n_items : INVALID_LIST_POSITION;
    }

    public Type get_item_type() {
        return typeof(Object);
    }

    public uint get_n_items() {
        return n_items;
    }

    public Object? get_item(uint position) {
        var part = part_at(position);
        return part != null ? part.list.get_item(position - part.start) : null;
    }

    public override void dispose() {
        if (_model != null) _model.items_changed.disconnect(on_lists_changed);
        _model = null;
        foreach (var part in parts) part.list.disconnect(part.handler);
        parts = new GenericArray<Part>();
        n_items = 0;
        base.dispose();
    }
}
