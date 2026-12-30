/**
 * Reports keyboard focus entering and leaving a widget. The focus is inside a
 * widget when the widget or one of its descendants has it.
 */
public class Glyph.FocusController : EventController {
    public signal void enter();
    public signal void leave();
}
