/**
 * A piece of text with its own style inside a [class@Text].
 */
public class Glyph.Span : Object, EventTarget {
    private unowned Text? _parent;
    private GenericArray<EventController> controllers = new GenericArray<EventController>();

    public string content { get; set; default = ""; }

    /**
     * The style of the span, null to use the style of the [class@Text].
     */
    public Style? style { get; set; }

    /**
     * A URL the span links to, which terminals supporting hyperlinks (OSC 8)
     * open on click. Null for no link.
     */
    public string? link { get; set; }

    /**
     * The text this span is part of.
     */
    public Text? parent {
        get { return _parent; }
    }

    internal void set_parent(Text? parent) {
        _parent = parent;
    }

    public Span(string content = "", Style? style = null) {
        Object(content: content, style: style);
    }

    /**
     * Adds a controller for mouse events over this span, which reach the span
     * before its [class@Text].
     */
    public void add_controller(EventController controller) {
        EventController.attach(controllers, this, controller);
    }

    public void remove_controller(EventController controller) {
        EventController.detach(controllers, controller);
    }

    public List<EventController> get_controllers() {
        return to_list<EventController>(controllers);
    }

    public EventTarget? get_event_parent() {
        return parent;
    }

    public Widget? get_widget() {
        return parent;
    }

    public override void dispose() {
        EventController.detach_all(controllers);
        base.dispose();
    }
}
