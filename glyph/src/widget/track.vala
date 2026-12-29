/**
 * The line of a [class@Slider] or [class@Meter]. [class@Thumb]s are placed at
 * their value, [class@Fill]s between them, and other children such as a label
 * get the whole track. Children are drawn on top of each other.
 */
public class Glyph.Track : Container {
    internal const string BLANK = " ";

    private TrackLayout layout = new TrackLayout();

    private Thumb? drag_thumb;
    // cells between the start of the thumb and the pointer holding it
    private int drag_offset = 0;
    private int drag_position = 0;
    private bool drag_moved = false;

    /**
     * The characters repeated along the track, each one cell wide.
     */
    public string grapheme { get; set; default = BLANK; }

    public Style? style { get; set; }

    construct {
        layout_manager = layout;
        hexpand = true;
        // a fill ends in a partial block only on a blank track
        notify["grapheme"].connect(() => queue_resize());
        notify["style"].connect(() => queue_draw());

        var click = new ClickController();
        click.button = MouseButton.LEFT;
        click.pressed.connect(on_pressed);
        click.dragged.connect(on_dragged);
        click.released.connect(on_released);
        click.cancelled.connect(end_drag);
        add_controller(click);
    }

    internal Range? get_range() {
        for (Widget? widget = parent; widget != null; widget = widget.parent) {
            if (widget is Range) return (Range)widget;
        }
        return null;
    }

    internal void set_orientation(Orientation orientation) {
        if (layout.orientation == orientation) return;
        layout.orientation = orientation;
        var expand = hexpand;
        hexpand = vexpand;
        vexpand = expand;
    }

    internal Thumb[] get_thumbs() {
        Thumb[] thumbs = {};
        foreach (var child in get_children()) {
            if (child is Thumb && child.visible) thumbs += (Thumb)child;
        }
        return thumbs;
    }

    // where thumbs are shown, which never pass the ones before them
    internal double[] shown_values(Thumb[] thumbs) {
        var range = get_range();
        var values = new double[thumbs.length];
        for (int i = 0; i < thumbs.length; i++) {
            values[i] = range != null ? range.normalize(thumbs[i].value) : 0;
            if (i > 0) values[i] = double.max(values[i], values[i - 1]);
        }
        return values;
    }

    internal double shown_value(Thumb thumb) {
        var thumbs = get_thumbs();
        var values = shown_values(thumbs);
        for (int i = 0; i < thumbs.length; i++) {
            if (thumbs[i] == thumb) return values[i];
        }
        return thumb.value;
    }

    // `value` kept between the thumbs before and after `thumb`
    internal double limit(Thumb thumb, double value) {
        var thumbs = get_thumbs();
        var values = shown_values(thumbs);
        for (int i = 0; i < thumbs.length; i++) {
            if (thumbs[i] != thumb) continue;
            if (i + 1 < thumbs.length) value = double.min(value, values[i + 1]);
            if (i > 0) value = double.max(value, values[i - 1]);
        }
        return value;
    }

    internal bool is_mirrored() {
        return get_range()?.is_mirrored() ?? false;
    }

    protected override void snapshot(Canvas canvas) {
        canvas.repeat(layout.orientation, 0, 0, canvas.width, canvas.height, grapheme, style);
        base.snapshot(canvas);
    }

    // cells between the lowest value's end of the track and `x`, `y`, relative to the border box
    private int position_at(int x, int y, out int length) {
        int content_x, content_y, content_width, content_height;
        content_box(out content_x, out content_y, out content_width, out content_height);
        var horizontal = layout.orientation == Orientation.HORIZONTAL;
        length = horizontal ? content_width : content_height;
        var position = horizontal ? x - content_x : y - content_y;
        return is_mirrored() ? length - 1 - position : position;
    }

    private static double value_at(Range range, int start, int room) {
        var fraction = room > 0 ? ((double)start / room).clamp(0, 1) : 0;
        return range.min_value + fraction * (range.max_value - range.min_value);
    }

    private bool on_pressed(MouseEvent event, int x, int y) {
        var slider = get_range() as Slider;
        var thumbs = get_thumbs();
        if (slider == null || thumbs.length == 0) return false;

        int length;
        var position = position_at(x, y, out length);
        var size = layout.thumb_length(this, thumbs, length);
        var starts = layout.thumb_starts(this, thumbs, length - size);

        // the last one is drawn on top
        var held = -1;
        for (int i = 0; i < thumbs.length; i++) {
            if (position >= starts[i] && position < starts[i] + size) held = i;
        }

        end_drag();
        if (held >= 0) {
            drag_offset = position - starts[held];
        } else {
            drag_offset = size / 2;
            var start = position - drag_offset;
            held = 0;
            for (int i = 1; i < thumbs.length; i++) {
                var distance = (starts[i] - start).abs();
                var closest = (starts[held] - start).abs();
                // of thumbs in the same place, the one that can move there
                if (distance < closest || (distance == closest && start > starts[i]))
                    held = i;
            }
        }

        drag_thumb = thumbs[held];
        drag_position = position;
        drag_moved = false;
        drag_thumb.update_dragging(true);
        drag_thumb.grab_focus();
        if (position < starts[held] || position >= starts[held] + size) {
            drag_moved = true;
            drag_thumb.move_to(value_at(slider, position - drag_offset, length - size));
        }
        return true;
    }

    private void on_dragged(MouseEvent event, int x, int y) {
        var slider = get_range() as Slider;
        if (drag_thumb == null) return;
        // the release was missed, or the thumb is gone
        if (event.button != MouseButton.LEFT || slider == null || drag_thumb.parent != this) {
            end_drag();
            return;
        }

        int length;
        var position = position_at(x, y, out length);
        // moving across the track, which would round the value to that of the cell
        if (position == drag_position)
            return;

        var thumbs = get_thumbs();
        var size = layout.thumb_length(this, thumbs, length);
        if (!drag_moved) pick_overlapping(thumbs, position > drag_position, length - size);
        drag_moved = true;
        drag_position = position;
        drag_thumb.move_to(value_at(slider, position - drag_offset, length - size));
    }

    // Only the first of several thumbs in the same cell can move down and only the last can move
    // up, so which one is held is decided by where it is dragged.
    private void pick_overlapping(Thumb[] thumbs, bool up, int room) {
        var starts = layout.thumb_starts(this, thumbs, room);
        var held = -1;
        for (int i = 0; i < thumbs.length; i++) {
            if (thumbs[i] == drag_thumb) held = i;
        }
        if (held < 0) return;

        var picked = held;
        for (int i = 0; i < thumbs.length; i++) {
            if (starts[i] != starts[held]) continue;
            picked = i;
            if (!up) break;
        }
        if (picked == held) return;

        drag_thumb.update_dragging(false);
        drag_thumb = thumbs[picked];
        drag_thumb.update_dragging(true);
        drag_thumb.grab_focus();
    }

    private bool on_released(MouseEvent event, int x, int y) {
        if (drag_thumb == null) return false;
        end_drag();
        return true;
    }

    private void end_drag() {
        if (drag_thumb == null) return;
        var thumb = drag_thumb;
        drag_thumb = null;
        thumb.update_dragging(false);
        (get_range() as Slider)?.change_end();
    }
}

/**
 * Places [class@Thumb]s and [class@Fill]s by the values of the [class@Range]
 * around the track.
 */
internal class Glyph.TrackLayout : LayoutManager {
    private const int NATURAL_LENGTH = 20;

    // follows the range, see `RangeLayout`
    public Orientation orientation = Orientation.HORIZONTAL;

    // all thumbs are as long as the longest, so that they are in the same place for the same value
    public int thumb_length(Track track, Thumb[] thumbs, int length) {
        var longest = 1;
        foreach (var thumb in thumbs) {
            int minimum, natural;
            thumb.measure(orientation, -1, out minimum, out natural);
            longest = int.max(longest, natural);
        }

        var slider = track.get_range() as Slider;
        if (slider != null && slider.page_size > 0) {
            var range = double.max(0, slider.max_value - slider.min_value);
            var shown = slider.page_size / (range + slider.page_size);
            longest = int.max(longest, (int)Math.round(shown * length));
        }
        return int.min(longest, length);
    }

    // cells between the lowest value's end of the track and each thumb
    public int[] thumb_starts(Track track, Thumb[] thumbs, int room) {
        var range = track.get_range();
        var values = track.shown_values(thumbs);
        var starts = new int[thumbs.length];
        for (int i = 0; i < thumbs.length; i++) {
            var fraction = range != null ? range.fraction_of(values[i]) : 0;
            starts[i] = (int)Math.round(fraction * room);
        }
        return starts;
    }

    public override void measure(
        Widget widget,
        Orientation measured,
        int for_size,
        out int minimum,
        out int natural
    ) {
        var along = measured == orientation;
        minimum = 1;
        natural = along ? NATURAL_LENGTH : 1;
        foreach (var child in visible_children(widget)) {
            if (along && child is Fill) continue;

            int child_minimum, child_natural;
            var size = (child is Fill || child is Thumb) ? -1 : for_size;
            child.measure(measured, size, out child_minimum, out child_natural);
            minimum = int.max(minimum, child_minimum);
            natural = int.max(natural, child_natural);
        }
    }

    public override void allocate(Widget widget, int width, int height) {
        var track = (Track)widget;
        var range = track.get_range();
        var mirrored = track.is_mirrored();
        var length = orientation == Orientation.HORIZONTAL ? width : height;
        var thumbs = track.get_thumbs();
        var thumb_size = thumb_length(track, thumbs, length);
        var starts = thumb_starts(track, thumbs, length - thumb_size);

        var thumb_index = 0;
        var fill_index = 0;
        foreach (var child in visible_children(widget)) {
            if (child is Thumb) {
                place(child, starts[thumb_index++], thumb_size, mirrored, width, height);
            } else if (child is Fill) {
                var fill = (Fill)child;
                int start = 0, end = 0, eighths = 0;
                if (thumbs.length == 0 && fill_index == 0 && range is Meter) {
                    var steps = can_end_partially(track, fill, range) ? 8 : 1;
                    var fraction = range.fraction_of(((Meter)range).value);
                    var filled = (int)Math.round(fraction * length * steps);
                    eighths = filled % steps;
                    end = (filled + steps - 1) / steps;
                } else if (thumbs.length == 1 && fill_index == 0) {
                    end = starts[0];
                } else if (fill_index + 1 < thumbs.length) {
                    start = starts[fill_index] + thumb_size;
                    end = int.max(start, starts[fill_index + 1]);
                }
                fill_index++;
                fill.place(orientation, mirrored, start, length, eighths);
                place(fill, start, end - start, mirrored, width, height);
            } else {
                child.allocate(0, 0, width, height);
            }
        }
    }

    // there are only blocks that are filled from the left and from the bottom
    private bool can_end_partially(Track track, Fill fill, Range range) {
        return fill.grapheme == Fill.FULL && track.grapheme == Track.BLANK && !range.inverted;
    }

    // `start` counts from the end of the track with the lowest value
    private void place(Widget child, int start, int size, bool mirrored, int width, int height) {
        var length = orientation == Orientation.HORIZONTAL ? width : height;
        var position = mirrored ? length - start - size : start;
        if (orientation == Orientation.HORIZONTAL) {
            child.allocate(position, 0, size, height);
        } else {
            child.allocate(0, position, width, size);
        }
    }
}
