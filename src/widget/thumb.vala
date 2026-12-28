/**
 * A handle on the [class@Track] of a [class@Slider], moved with the mouse or,
 * while it has the focus, with the arrow keys, Page Up, Page Down, Home and End.
 */
public class Glyph.Thumb : Widget {
    private double _value = 0;
    private bool _dragging = false;

    /**
     * Kept as it is set, but shown within the range, on a
     * [property@Slider:step] and not before the previous thumb. The user can
     * only move it to such values.
     *
     * Setting it does nothing while [property@Thumb:dragging].
     */
    [CCode (notify=false)]
    public double value {
        get { return _value; }
        set {
            if (!_dragging) update_value(value);
        }
    }

    /**
     * Whether the thumb is held with the mouse.
     */
    [CCode (notify=false)]
    public bool dragging {
        get { return _dragging; }
    }

    /**
     * The characters repeated along the thumb.
     */
    public string grapheme { get; set; default = "●"; }

    public Style? style { get; set; }

    public Thumb(double value = 0) {
        Object(value: value);
    }

    construct {
        focusable = true;
        notify["grapheme"].connect(() => queue_resize());
        notify["style"].connect(() => queue_draw());

        var keys = new KeyController();
        keys.key_pressed.connect(on_key);
        add_controller(keys);
    }

    internal void update_dragging(bool dragging) {
        if (_dragging == dragging) return;
        _dragging = dragging;
        notify_property("dragging");
    }

    private bool update_value(double value) {
        if (_value == value) return false;
        _value = value;
        notify_property("value");
        queue_resize();
        return true;
    }

    // moves it on behalf of the user, as far as its neighbors allow, and returns whether it did
    internal bool move_to(double value) {
        var track = parent as Track;
        var slider = track?.get_range() as Slider;
        if (slider == null || !update_value(track.limit(this, slider.normalize(value))))
            return false;
        slider.change();
        return true;
    }

    private bool on_key(KeyEvent event) {
        var track = parent as Track;
        var slider = track?.get_range() as Slider;
        var modifiers = event.modifiers & ~(Modifiers.CAPS_LOCK | Modifiers.NUM_LOCK);
        if (slider == null || modifiers != Modifiers.NONE) return false;

        var horizontal = slider.orientation == Orientation.HORIZONTAL;
        var step = slider.keyboard_step();
        var page = slider.keyboard_page_step();
        var step_x = horizontal && slider.inverted ? -step : step;
        var step_y = !horizontal && slider.inverted ? -step : step;
        var current = track.shown_value(this);

        double target;
        switch (event.key) {
            case Key.RIGHT:
                target = current + step_x;
                break;
            case Key.LEFT:
                target = current - step_x;
                break;
            case Key.UP:
                target = current + step_y;
                break;
            case Key.DOWN:
                target = current - step_y;
                break;
            case Key.PAGE_UP:
                target = current + (step_y > 0 ? page : -page);
                break;
            case Key.PAGE_DOWN:
                target = current - (step_y > 0 ? page : -page);
                break;
            case Key.HOME:
                target = slider.min_value;
                break;
            case Key.END:
                target = slider.max_value;
                break;
            default:
                return false;
        }

        if (move_to(target)) slider.change_end();
        return true;
    }

    protected override void measure_content(
        Orientation measured,
        int for_size,
        out int minimum,
        out int natural
    ) {
        var graphemes = get_terminal()?.grapheme_clusters ?? false;
        minimum =
            natural = measured == Orientation.HORIZONTAL ? widest_cluster(grapheme, graphemes) : 1;
    }

    protected override void snapshot(Canvas canvas) {
        var orientation = (parent as Track)?.get_range()?.orientation ?? Orientation.HORIZONTAL;
        canvas.repeat(orientation, 0, 0, canvas.width, canvas.height, grapheme, style);
    }
}
