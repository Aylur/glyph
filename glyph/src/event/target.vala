/**
 * An object that receives events: a [class@Widget], or a [class@Span] inside a
 * [class@Text].
 */
public interface Glyph.EventTarget : Object {
    public abstract List<EventController> get_controllers();
    public abstract void add_controller(EventController controller);
    public abstract void remove_controller(EventController controller);

    /**
     * The next target an event bubbles to.
     */
    public abstract EventTarget? get_event_parent();

    /**
     * The widget whose border box event coordinates are relative to.
     */
    public abstract Widget? get_widget();
}
