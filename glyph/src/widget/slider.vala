/**
 * Lets the user pick a value by moving the [class@Thumb] on its [class@Track],
 * or a range of values with several of them. With a
 * [property@Slider:page-size] it works like a scrollbar.
 */
public class Glyph.Slider : Range {
    /**
     * Values are multiples of it, counted from [property@Range:min-value]. 0
     * allows any value, with keys and the wheel moving a thumb by a hundredth of
     * the range.
     */
    public double step { get; set; default = 0; }

    /**
     * How far Page Up and Page Down move a thumb, 0 for a tenth of the range.
     */
    public double page_step { get; set; default = 0; }

    /**
     * How much of the content is in view when used as a scrollbar, which makes
     * the thumb as long as that part of the track. 0 for a thumb of its own size.
     */
    public double page_size { get; set; default = 0; }

    /**
     * Emitted when the user moves a thumb.
     */
    public signal void change();

    /**
     * Emitted when the user is done moving a thumb: after each key and wheel
     * step that moved it, and when it is released with the mouse.
     */
    public signal void change_end();

    construct {
        notify["step"].connect(() => queue_resize());
        notify["page-size"].connect(() => queue_resize());

        var scroll = new ScrollController();
        scroll.scroll.connect(on_scroll);
        add_controller(scroll);
    }

    /**
     * The visible thumbs, from the lowest value to the highest.
     */
    public Thumb[] get_thumbs() {
        var track = get_track();
        return track != null ? track.get_thumbs() : new Thumb[] {};
    }

    internal double keyboard_step() {
        return step > 0 ? step : (max_value - min_value) / 100;
    }

    internal double keyboard_page_step() {
        return page_step > 0 ? page_step : (max_value - min_value) / 10;
    }

    internal override double normalize(double value) {
        var normalized = base.normalize(value);
        if (step <= 0) return normalized;
        return base.normalize(min_value + Math.round((normalized - min_value) / step) * step);
    }

    private bool on_scroll(int dx, int dy) {
        var track = get_track();
        if (track == null) return false;

        // with several thumbs the wheel moves the one with the focus
        var thumbs = track.get_thumbs();
        Thumb? thumb = thumbs.length == 1 ? thumbs[0] : null;
        foreach (var item in thumbs) {
            if (item.has_focus) thumb = item;
        }
        if (thumb == null) return false;

        var amount = keyboard_step();
        if (page_size > 0) {
            // like GTK's scrollbars
            amount = double.max(amount, Math.pow(page_size, 2.0 / 3.0));
        } else {
            dy = -dy;
        }

        // at an end the wheel is left to a viewport around the slider
        if (!thumb.move_to(track.shown_value(thumb) + (dx + dy) * amount))
            return false;
        change_end();
        return true;
    }
}
