/**
 * Reports keyboard focus moving into and out of a widget. The focus is inside
 * a widget while the widget itself or one of its descendants has it.
 */
public class Glyph.FocusController : EventController {
    public signal void enter();
    public signal void leave();
}
