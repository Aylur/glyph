/**
 * Tracks the pointer over a widget or span. All widgets under the pointer get
 * these signals, whatever the propagation phase. Coordinates are relative to the
 * border box of the widget, or of the [class@Text] for a span.
 */
public class Glyph.MotionController : EventController {
    public signal void enter(int x, int y);
    public signal void leave();
    public signal void motion(int x, int y);
}
