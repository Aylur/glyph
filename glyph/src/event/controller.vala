/**
 * When a controller sees events while they travel through the widget tree.
 * Events go from the root down to their target and back up, see
 * [class@EventController].
 */
public enum Glyph.PropagationPhase {
    /**
     * On the way down, before any widget below sees the event.
     */
    CAPTURE,

    /**
     * Only when its widget or span is the target of the event.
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
 * Key events target the focus widget of the [class@Root] and mouse events the
 * widget or span under the pointer. An event is first offered to `CAPTURE`
 * controllers from the root down to the target, then to `TARGET` and `BUBBLE`
 * controllers from the target back up. A handler returning true stops it.
 */
public abstract class Glyph.EventController : Object {
    private unowned EventTarget? _owner;

    /**
     * The widget or span the controller is added to.
     */
    public EventTarget? owner {
        get { return _owner; }
    }

    public PropagationPhase propagation_phase { get; set; default = PropagationPhase.BUBBLE; }

    internal bool handles(PropagationPhase phase, bool is_target) {
        if (phase == PropagationPhase.CAPTURE) return propagation_phase == PropagationPhase.CAPTURE;
        if (propagation_phase == PropagationPhase.TARGET) return is_target;
        return propagation_phase == PropagationPhase.BUBBLE;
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
