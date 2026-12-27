/**
 * Routes terminal input to the controllers of the widgets and spans of a [class@Root].
 */
internal class Glyph.Dispatcher {
    private unowned Root root;

    // everything under the pointer, from the root down
    private EventTarget[] hovered = {};
    // where the last press went, so the release goes there too
    private EventTarget[]? pressed;

    public Dispatcher(Root root) {
        this.root = root;
    }

    public void reset() {
        foreach (var target in hovered) leave(target);
        hovered = {};
        pressed = null;
    }

    public void key(KeyEvent event) {
        EventTarget target = root.focus_widget;
        if (root.focus_widget == null || root.focus_widget.get_root() != root) target = root;

        propagate(path_to(target), (controller, phase, is_target) => {
            var keys = controller as KeyController;
            if (keys == null || !keys.handles(phase, is_target)) return false;
            return event.action == KeyAction.RELEASE
                ? keys.key_released(event)
                : keys.key_pressed(event);
        });
    }

    public void mouse(MouseEvent event) {
        var x = event.x - root.x;
        var y = event.y - root.y;
        var target = root.pick_target(x, y);
        var path = target != null ? path_to(target) : new EventTarget[] {};

        switch (event.action) {
            case MouseAction.MOTION:
                hover(path, x, y);
                foreach (var item in path) {
                    int local_x, local_y;
                    local(item, x, y, out local_x, out local_y);
                    foreach (var controller in item.get_controllers()) {
                        (controller as MotionController)?.motion(local_x, local_y);
                    }
                }
                break;

            case MouseAction.PRESS:
                hover(path, x, y);
                pressed = path;
                click(path, event, x, y, true);
                break;

            case MouseAction.RELEASE:
                click(pressed ?? path, event, x, y, false);
                pressed = null;
                hover(path, x, y);
                break;

            case MouseAction.SCROLL:
                var dx = event.button == MouseButton.WHEEL_LEFT
                    ? -1
                    : event.button == MouseButton.WHEEL_RIGHT ? 1 : 0;
                var dy = event.button == MouseButton.WHEEL_UP
                    ? -1
                    : event.button == MouseButton.WHEEL_DOWN ? 1 : 0;
                propagate(path, (controller, phase, is_target) => {
                    var scroll = controller as ScrollController;
                    return (
                        scroll != null && scroll.handles(phase, is_target) && scroll.scroll(dx, dy)
                    );
                });
                break;
        }
    }

    private void click(EventTarget[] path, MouseEvent event, int x, int y, bool press) {
        propagate(path, (controller, phase, is_target) => {
            var click = controller as ClickController;
            if (click == null || !click.handles(phase, is_target) || !click.accepts(event.button))
                return false;

            int local_x, local_y;
            local(controller.owner, x, y, out local_x, out local_y);
            return press
                ? click.pressed(event, local_x, local_y)
                : click.released(event, local_x, local_y);
        });
    }

    private delegate bool Handler(
        EventController controller,
        PropagationPhase phase,
        bool is_target
    );

    // `path` goes from the root down to the target
    private static void propagate(EventTarget[] path, Handler handler) {
        if (path.length == 0) return;
        var target = path[path.length - 1];

        foreach (var item in path) {
            foreach (var controller in item.get_controllers()) {
                if (handler(controller, PropagationPhase.CAPTURE, item == target)) return;
            }
        }

        for (int i = path.length - 1; i >= 0; i--) {
            foreach (var controller in path[i].get_controllers()) {
                if (handler(controller, PropagationPhase.BUBBLE, path[i] == target)) return;
            }
        }
    }

    private void hover(EventTarget[] path, int x, int y) {
        for (int i = hovered.length - 1; i >= 0; i--) {
            if (!contains(path, hovered[i])) leave(hovered[i]);
        }
        foreach (var target in path) {
            if (contains(hovered, target)) continue;

            int local_x, local_y;
            local(target, x, y, out local_x, out local_y);
            foreach (var controller in target.get_controllers()) {
                (controller as MotionController)?.enter(local_x, local_y);
            }
        }
        hovered = path;
    }

    private static void leave(EventTarget target) {
        foreach (var controller in target.get_controllers()) {
            (controller as MotionController)?.leave();
        }
    }

    // from the root down to `target`
    private static EventTarget[] path_to(EventTarget target) {
        EventTarget[] reversed = {};
        for (EventTarget? item = target; item != null; item = item.get_event_parent())
            reversed += item;

        var path = new EventTarget[reversed.length];
        for (int i = 0; i < reversed.length; i++) path[i] = reversed[reversed.length - 1 - i];
        return path;
    }

    private void local(EventTarget target, int x, int y, out int local_x, out int local_y) {
        local_x = x;
        local_y = y;
        var widget = target.get_widget();
        if (widget != null) root.translate_coordinates(widget, x, y, out local_x, out local_y);
    }

    private static bool contains(EventTarget[] path, EventTarget target) {
        foreach (var item in path) {
            if (item == target) return true;
        }
        return false;
    }
}
