/**
 * Tracks the pointer over a widget or span. Every widget under the pointer,
 * not only the innermost one, gets these signals, so the propagation phase
 * does not apply. Coordinates are relative to the border box of the widget,
 * or of the [class@Text] for a span.
 */
public class Glyph.MotionController : EventController {
    public signal void enter(int x, int y);
    public signal void leave();
    public signal void motion(int x, int y);
}
