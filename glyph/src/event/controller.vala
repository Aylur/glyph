/**
 * The point at which an [class@EventController] sees an event. Events go from the
 * root down to their target and back up.
 */
public enum Glyph.PropagationPhase {
    /**
     * On the way down, before the widgets below.
     */
    CAPTURE,

    /**
     * Only when the widget or span is the target of the event.
     */
    TARGET,

    /**
     * On the way back up, after the widgets below.
     */
    BUBBLE,
}

/**
 * Handles events for the [class@Widget] or [class@Span] it is added to.
 *
 * Key events target the focus widget of the [class@Root], mouse events the widget
 * or span under the pointer. Controllers see an event in this order, until a
 * handler returns true to stop it:
 *
 *  - `CAPTURE` controllers, from the root down to the target
 *  - `TARGET` controllers of the target and `BUBBLE` controllers, from the target up to the root
 */
public abstract class Glyph.EventController : Object {
    private unowned EventTarget? _owner;

    /**
     * The widget or span the controller is added to.
     */
    public EventTarget? owner {
        get { return _owner; }
    }

    public PropagationPhase propagation_phase { get; set; default = BUBBLE; }

    internal bool handles(PropagationPhase phase, bool is_target) {
        if (phase == CAPTURE) return propagation_phase == CAPTURE;
        if (propagation_phase == TARGET) return is_target;
        return propagation_phase == BUBBLE;
    }

    internal static void attach(
        GenericArray<EventController> controllers,
        EventTarget owner,
        EventController controller
    ) {
        if (controller.owner != null) {
            critical(
                "add_controller: the controller is already added to %s",
                controller.owner.get_type().name()
            );
            return;
        }
        controller._owner = owner;
        controllers.add(controller);
    }

    internal static void detach(
        GenericArray<EventController> controllers,
        EventController controller
    ) {
        if (controllers.remove(controller)) controller._owner = null;
    }

    // for an owner that goes away, which others may hold its controllers longer than
    internal static void detach_all(GenericArray<EventController> controllers) {
        foreach (var controller in controllers) controller._owner = null;
        controllers.length = 0;
    }
}
