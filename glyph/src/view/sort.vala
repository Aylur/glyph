/**
 * Decides the order of the items of a [class@SortListModel].
 */
public abstract class Glyph.Sorter : Object {
    /**
     * Emit this when the order of items may be different.
     */
    public signal void changed();

    /**
     * Returns less than 0 when `a` goes before `b`, more than 0 when it goes
     * after it, and 0 when either can be first.
     */
    public abstract int compare(Object a, Object b);
}

public delegate int Glyph.CustomSortFunc(Object a, Object b);

/**
 * Orders items with a function, and keeps them as they are without one.
 */
public class Glyph.CustomSorter : Sorter {
    private CustomSortFunc? func;

    public CustomSorter(owned CustomSortFunc? func = null) {
        Object();
        this.func = (owned)func;
    }

    public void set_sort_func(owned CustomSortFunc? func) {
        this.func = (owned)func;
        changed();
    }

    public override int compare(Object a, Object b) {
        return func == null ? 0 : func(a, b);
    }
}

/**
 * The items of another list ordered by a [class@Sorter]. Items that compare
 * equal stay in the order they have in the list.
 */
public class Glyph.SortListModel : Object, ListModel, SectionModel {
    private class Entry {
        public Object item;
        // in `model`
        public uint position;
        public bool removed = false;
        public bool starts_section = false;
        // the entry `starts_section` was decided with, only to tell whether it is still the same
        public void* previous = null;
    }

    private ListModel? _model;
    private Sorter? _sorter;
    private Sorter? _section_sorter;
    private GenericArray<Entry> source = new GenericArray<Entry>();
    private GenericArray<Entry> sorted = new GenericArray<Entry>();

    /**
     * The list with the items.
     */
    [CCode (notify=false)]
    public ListModel? model {
        get { return _model; }
        set {
            if (_model == value) return;

            if (_model != null) _model.items_changed.disconnect(on_items_changed);
            _model = value;
            if (_model != null) _model.items_changed.connect(on_items_changed);
            on_items_changed(0, source.length, _model?.get_n_items() ?? 0);
            notify_property("model");
        }
    }

    /**
     * Decides the order of the items, that of the list when null.
     */
    [CCode (notify=false)]
    public Sorter? sorter {
        get { return _sorter; }
        set {
            if (_sorter == value) return;

            if (_sorter != null) _sorter.changed.disconnect(resort);
            _sorter = value;
            if (_sorter != null) _sorter.changed.connect(resort);
            resort();
            notify_property("sorter");
        }
    }

    /**
     * Groups the items into sections, all of them are in one when null. Items it
     * compares equal are in the same section, ordered by
     * [property@SortListModel:sorter]. The others are ordered by this first.
     */
    [CCode (notify=false)]
    public Sorter? section_sorter {
        get { return _section_sorter; }
        set {
            if (_section_sorter == value) return;

            if (_section_sorter != null)
                _section_sorter.changed.disconnect(on_section_sorter_changed);
            _section_sorter = value;
            if (_section_sorter != null) _section_sorter.changed.connect(on_section_sorter_changed);
            on_section_sorter_changed();
            notify_property("section-sorter");
        }
    }

    public SortListModel(ListModel? model = null, Sorter? sorter = null) {
        Object(sorter: sorter, model: model);
    }

    private int compare(Entry a, Entry b) {
        var order = _section_sorter?.compare(a.item, b.item) ?? 0;
        if (order == 0 && _sorter != null) order = _sorter.compare(a.item, b.item);
        if (order != 0) return order;
        return a.position < b.position ? -1 : (a.position > b.position ? 1 : 0);
    }

    private void on_items_changed(uint position, uint removed, uint added) {
        var changed = new GenericArray<Entry>(source.length - removed + added);
        var added_entries = new GenericArray<Entry>(added);
        for (uint i = 0; i < position; i++) changed.add(source[i]);
        for (uint i = position; i < position + removed; i++) source[i].removed = true;
        for (uint i = position; i < position + added; i++) {
            var entry = new Entry();
            entry.item = _model.get_item(i);
            entry.position = i;
            changed.add(entry);
            added_entries.add(entry);
        }
        for (uint i = position + removed; i < source.length; i++) {
            source[i].position = changed.length;
            changed.add(source[i]);
        }
        source = changed;
        added_entries.sort_with_data(compare);

        var kept = new GenericArray<Entry>(sorted.length);
        foreach (var entry in sorted) {
            if (!entry.removed) kept.add(entry);
        }
        var result = new GenericArray<Entry>(source.length);
        var next = 0;
        foreach (var entry in added_entries) {
            // comparing can be slow, so this looks up the place instead of going through all of them
            var low = next;
            var high = kept.length;
            while (low < high) {
                var middle = (low + high) / 2;
                if (compare(kept[middle], entry) < 0) {
                    low = middle + 1;
                } else {
                    high = middle;
                }
            }
            while (next < low) result.add(kept[next++]);
            result.add(entry);
        }
        while (next < kept.length) result.add(kept[next++]);
        replace_sorted(result);
    }

    private void resort() {
        var result = new GenericArray<Entry>(source.length);
        // in the current order, which is often close to the new one
        foreach (var entry in sorted)
            result.add(entry);
        result.sort_with_data(compare);
        replace_sorted(result);
    }

    private void on_section_sorter_changed() {
        foreach (var entry in sorted) entry.previous = null;
        resort();
        if (sorted.length > 0) sections_changed(0, sorted.length);
    }

    private void replace_sorted(GenericArray<Entry> result) {
        Entry? previous = null;
        foreach (var entry in result) {
            if (previous == null) {
                entry.starts_section = true;
            } else if (entry.previous != (void*)previous) {
                entry.starts_section =
                    _section_sorter != null &&
                    _section_sorter.compare(previous.item, entry.item) != 0;
            }
            entry.previous = (void*)previous;
            previous = entry;
        }

        // keeps the removed entries until here, so that no new one has the address of a `previous`
        var old = sorted;
        sorted = result;

        var shorter = int.min(old.length, sorted.length);
        var before = 0;
        while (before < shorter && old[before] == sorted[before]) before++;
        var after = 0;
        while (
            after < shorter - before &&
            old[old.length - 1 - after] == sorted[sorted.length - 1 - after]
        )
            after++;

        var removed = old.length - before - after;
        var added = sorted.length - before - after;
        if (removed > 0 || added > 0) items_changed(before, removed, added);
    }

    public Type get_item_type() {
        return _model?.get_item_type() ?? typeof(Object);
    }

    public uint get_n_items() {
        return sorted.length;
    }

    public Object? get_item(uint position) {
        return position < sorted.length ? sorted[position].item : null;
    }

    public void get_section(uint position, out uint start, out uint end) {
        if (_section_sorter == null || position >= sorted.length) {
            get_only_section(sorted.length, position, out start, out end);
            return;
        }
        start = position;
        while (!sorted[start].starts_section) start--;
        end = position + 1;
        while (end < sorted.length && !sorted[end].starts_section) end++;
    }

    public override void dispose() {
        if (_model != null) _model.items_changed.disconnect(on_items_changed);
        if (_sorter != null) _sorter.changed.disconnect(resort);
        if (_section_sorter != null) _section_sorter.changed.disconnect(on_section_sorter_changed);
        _model = null;
        _sorter = null;
        _section_sorter = null;
        source = new GenericArray<Entry>();
        sorted = new GenericArray<Entry>();
        base.dispose();
    }
}
