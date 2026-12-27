/**
 * Reports mouse button presses and releases. Coordinates are relative to the
 * border box of the widget, or of the [class@Text] for a span.
 *
 * A release goes to the controllers that saw the press, even when the pointer
 * moved off their widget in between.
 */
public class Glyph.ClickController : EventController {
    /**
     * The button to report, [enum@Glyph.MouseButton.NONE] for any.
     */
    public MouseButton button { get; set; default = MouseButton.NONE; }

    /**
     * Return true to stop the event.
     */
    public signal bool pressed(MouseEvent event, int x, int y);

    /**
     * Return true to stop the event.
     */
    public signal bool released(MouseEvent event, int x, int y);

    internal bool accepts(MouseButton pressed_button) {
        return button == MouseButton.NONE || button == pressed_button;
    }
}
