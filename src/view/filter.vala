/**
 * Decides which items of a [class@FilterListModel] are shown.
 */
public abstract class Glyph.Filter : Object {
    /**
     * Emit this when items may match that did not before, or the other way around.
     */
    public signal void changed();

    public abstract bool match(Object item);
}

public delegate bool Glyph.CustomFilterFunc(Object item);

/**
 * Shows the items a function returns true for, and all of them without one.
 */
public class Glyph.CustomFilter : Filter {
    private CustomFilterFunc? func;

    public CustomFilter(owned CustomFilterFunc? func = null) {
        Object();
        this.func = (owned)func;
    }

    public void set_filter_func(owned CustomFilterFunc? func) {
        this.func = (owned)func;
        changed();
    }

    public override bool match(Object item) {
        return func == null || func(item);
    }
}

/**
 * The items of another list that match a [class@Filter], in the same order. Its
 * sections are those of the list when it is a [iface@SectionModel], without the
 * ones that have no matching items.
 */
public class Glyph.FilterListModel : Object, ListModel, SectionModel {
    private ListModel? _model;
    private Filter? _filter;
    // where the matching items are in `model`, ascending
    private uint[] positions = {};

    /**
     * The list with the items.
     */
    [CCode (notify=false)]
    public ListModel? model {
        get { return _model; }
        set {
            if (_model == value) return;

            var removed = _model?.get_n_items() ?? 0;
            disconnect_model();
            _model = value;
            if (_model != null) _model.items_changed.connect(on_items_changed);
            var sections = _model as SectionModel;
            if (sections != null) sections.sections_changed.connect(on_sections_changed);
            on_items_changed(0, removed, _model?.get_n_items() ?? 0);
            notify_property("model");
        }
    }

    /**
     * Decides which items are shown, all of them when null.
     */
    [CCode (notify=false)]
    public Filter? filter {
        get { return _filter; }
        set {
            if (_filter == value) return;

            if (_filter != null) _filter.changed.disconnect(refilter);
            _filter = value;
            if (_filter != null) _filter.changed.connect(refilter);
            refilter();
            notify_property("filter");
        }
    }

    public FilterListModel(ListModel? model = null, Filter? filter = null) {
        Object(filter: filter, model: model);
    }

    private void disconnect_model() {
        if (_model != null) _model.items_changed.disconnect(on_items_changed);
        var sections = _model as SectionModel;
        if (sections != null) sections.sections_changed.disconnect(on_sections_changed);
    }

    private uint[] find_matching(uint position, uint n_items) {
        uint[] matching = {};
        for (uint i = position; i < position + n_items; i++) {
            if (_filter == null || _filter.match(_model.get_item(i))) matching += i;
        }
        return matching;
    }

    // how many of the matching items are before `position` in `model`
    private uint matching_before(uint position) {
        uint low = 0;
        uint high = positions.length;
        while (low < high) {
            var middle = (low + high) / 2;
            if (positions[middle] < position) {
                low = middle + 1;
            } else {
                high = middle;
            }
        }
        return low;
    }

    private void on_items_changed(uint position, uint removed, uint added) {
        var matching = find_matching(position, added);
        var first = matching_before(position);
        var last = matching_before(position + removed);

        var result = new uint[positions.length - (last - first) + matching.length];
        for (uint i = 0; i < first; i++) result[i] = positions[i];
        for (uint i = 0; i < matching.length; i++) result[first + i] = matching[i];
        for (uint i = last; i < positions.length; i++)
            result[i - last + first + matching.length] = positions[i] - removed + added;
        positions = result;

        if (last > first || matching.length > 0)
            items_changed(first, last - first, matching.length);
    }

    private void on_sections_changed(uint position, uint n_items) {
        var first = matching_before(position);
        var last = matching_before(position + n_items);
        if (last > first) sections_changed(first, last - first);
    }

    private void refilter() {
        var old = positions;
        positions = find_matching(0, _model?.get_n_items() ?? 0);

        var shorter = uint.min(old.length, positions.length);
        uint before = 0;
        while (before < shorter && old[before] == positions[before]) before++;
        uint after = 0;
        while (
            after < shorter - before &&
            old[old.length - 1 - after] == positions[positions.length - 1 - after]
        )
            after++;

        var removed = old.length - before - after;
        var added = positions.length - before - after;
        if (removed > 0 || added > 0) items_changed(before, removed, added);
    }

    public Type get_item_type() {
        return _model?.get_item_type() ?? typeof(Object);
    }

    public uint get_n_items() {
        return positions.length;
    }

    public Object? get_item(uint position) {
        if (position >= positions.length) return null;
        return _model.get_item(positions[position]);
    }

    public void get_section(uint position, out uint start, out uint end) {
        var sections = _model as SectionModel;
        if (sections == null || position >= positions.length) {
            get_only_section(positions.length, position, out start, out end);
            return;
        }
        sections.get_section(positions[position], out start, out end);
        start = matching_before(start);
        end = matching_before(end);
    }

    public override void dispose() {
        disconnect_model();
        if (_filter != null) _filter.changed.disconnect(refilter);
        _model = null;
        _filter = null;
        positions = {};
        base.dispose();
    }
}
