/**
 * A handle on the [class@Track] of a [class@Slider]. The user moves it by dragging,
 * or with these keys while it has focus:
 *
 *  - Left, Right, Up, Down: moves it by [property@Slider:step]
 *  - Page Up, Page Down: moves it by [property@Slider:page-step]
 *  - Home: moves it to the lowest value
 *  - End: moves it to the highest value
 */
public class Glyph.Thumb : Widget {
    private double _value = 0;
    private bool _dragging = false;

    /**
     * The value as it was set, which can differ from the one shown. The thumb is shown,
     * and moved by the user, only at values that are:
     *
     *  - within the range
     *  - on a [property@Slider:step]
     *  - not before the previous thumb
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
     * Whether the user is dragging the thumb with the mouse.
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
        if (slider == null || modifiers != NONE) return false;

        var horizontal = slider.orientation == HORIZONTAL;
        var step = slider.keyboard_step();
        var page = slider.keyboard_page_step();
        var step_x = horizontal && slider.inverted ? -step : step;
        var step_y = !horizontal && slider.inverted ? -step : step;
        var current = track.shown_value(this);

        double target;
        switch (event.key) {
            case RIGHT:
                target = current + step_x;
                break;
            case LEFT:
                target = current - step_x;
                break;
            case UP:
                target = current + step_y;
                break;
            case DOWN:
                target = current - step_y;
                break;
            case PAGE_UP:
                target = current + (step_y > 0 ? page : -page);
                break;
            case PAGE_DOWN:
                target = current - (step_y > 0 ? page : -page);
                break;
            case HOME:
                target = slider.min_value;
                break;
            case END:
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
        minimum = natural = measured == HORIZONTAL ? widest_cluster(grapheme, graphemes) : 1;
    }

    protected override void draw_content(Canvas canvas) {
        var orientation = (parent as Track)?.get_range()?.orientation ?? Orientation.HORIZONTAL;
        canvas.repeat(orientation, 0, 0, canvas.width, canvas.height, grapheme, style);
    }
}
