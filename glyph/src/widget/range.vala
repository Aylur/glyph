/**
 * Base class of widgets that show values on a [class@Track], which can be nested
 * anywhere inside their child:
 *
 *  - [class@Slider]
 *  - [class@Meter]
 *
 * Values grow along [property@Orientable:orientation], to the right or upwards unless
 * [property@Range:inverted].
 */
public abstract class Glyph.Range : Container, Orientable {
    public Widget? child {
        get { return first_child; }
        set { replace_child(value); }
    }

    public Orientation orientation { get; set; }

    public double min_value { get; set; default = 0; }
    public double max_value { get; set; default = 1.0; }

    /**
     * Whether values grow to the left or downwards instead.
     */
    public bool inverted { get; set; }

    construct {
        layout_manager = new RangeLayout();
        notify["orientation"].connect(() => queue_resize());
        notify["min-value"].connect(() => queue_resize());
        notify["max-value"].connect(() => queue_resize());
        notify["inverted"].connect(() => queue_resize());
    }

    public override void insert_child(Widget child, Widget? before = null) {
        this.child = child;
    }

    public override void remove_child(Widget child) {
        if (this.child == child) this.child = null;
    }

    internal Track? get_track() {
        return find_track(this);
    }

    private static Track? find_track(Container container) {
        foreach (var child in container.get_children()) {
            if (child is Track) return (Track)child;
            var inner = child as Container;
            var found = inner != null ? find_track(inner) : null;
            if (found != null) return found;
        }
        return null;
    }

    // whether the lowest value is at the right or bottom end
    internal bool is_mirrored() {
        return (orientation == VERTICAL) != inverted;
    }

    // how far along the track `value` is, from 0 to 1
    internal double fraction_of(double value) {
        var range = max_value - min_value;
        var fraction = range > 0 ? (value - min_value) / range : 0;
        // also false for NaN
        return fraction > 0 ? double.min(fraction, 1) : 0;
    }

    // the closest value a thumb can have
    internal virtual double normalize(double value) {
        // also false for NaN
        return value > min_value ? double.min(value, double.max(min_value, max_value)) : min_value;
    }
}

// tells the track which way it goes first, since that decides how it expands inside of the child
internal class Glyph.RangeLayout : BinLayout {
    public override void measure(
        Widget widget,
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        var range = (Range)widget;
        range.get_track()?.set_orientation(range.orientation);
        base.measure(widget, orientation, for_size, out minimum, out natural);
    }

    public override void allocate(Widget widget, int width, int height) {
        // not every parent measures its child first
        var range = (Range)widget;
        range.get_track()?.set_orientation(range.orientation);
        base.allocate(widget, width, height);
    }
}
