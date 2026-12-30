/**
 * Reports mouse button presses and releases. Coordinates are relative to the
 * border box of the widget, or of the [class@Text] for a span.
 *
 * A controller that saw the press also gets the release, even when the pointer has
 * left the widget.
 */
public class Glyph.ClickController : EventController {
    /**
     * The button to report, [enum@Glyph.MouseButton.NONE] for any.
     */
    public MouseButton button { get; set; default = NONE; }

    /**
     * Return true to stop the event.
     */
    public signal bool pressed(MouseEvent event, int x, int y);

    /**
     * Return true to stop the event.
     */
    public signal bool released(MouseEvent event, int x, int y);

    /**
     * Emitted when the pointer moves after a press the controller saw, even outside of
     * the widget.
     */
    internal signal void dragged(MouseEvent event, int x, int y);

    /**
     * Emitted instead of a release when the root is closed.
     */
    internal signal void cancelled();

    internal bool accepts(MouseButton pressed_button) {
        return button == NONE || button == pressed_button;
    }
}
