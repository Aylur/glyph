/**
 * Routes terminal input to the controllers of the widgets and spans of a [class@Root].
 */
internal class Glyph.Dispatcher {
    private unowned Root root;

    // The paths that are kept have null in place of the root, which owns this and would never be
    // freed with a reference to it here.

    // everything under the pointer, from the root down
    private EventTarget?[] hovered = {};
    // where the press of each button that is held went, so the release goes there too
    private GenericArray<Press> presses = new GenericArray<Press>();

    private class Press {
        public MouseButton button;
        public EventTarget?[] path;
    }

    private EventTarget?[] without_root(EventTarget[] path) {
        var kept = new EventTarget?[path.length];
        for (int i = 0; i < path.length; i++) kept[i] = path[i] == root ? null : path[i];
        return kept;
    }

    private EventTarget[] with_root(EventTarget?[] kept) {
        var path = new EventTarget[kept.length];
        for (int i = 0; i < kept.length; i++) path[i] = kept[i] ?? root;
        return path;
    }

    public Dispatcher(Root root) {
        this.root = root;
    }

    public void reset() {
        foreach (var target in with_root(hovered)) leave(target);
        hovered = {};
        var held = presses;
        presses = new GenericArray<Press>();
        foreach (var press in held) {
            foreach (var target in with_root(press.path)) {
                foreach (var controller in target.get_controllers()) {
                    var click = controller as ClickController;
                    if (click != null && click.accepts(press.button)) click.cancelled();
                }
            }
        }
    }

    private Press? take_press(MouseButton button) {
        for (uint i = 0; i < presses.length; i++) {
            if (presses[i].button == button) return presses.steal_index(i);
        }
        return null;
    }

    public void key(KeyEvent event) {
        EventTarget target = root.focus_widget;
        if (root.focus_widget == null || root.focus_widget.get_root() != root) target = root;

        var handled = propagate(path_to(target), (controller, phase, is_target) => {
            var keys = controller as KeyController;
            if (keys == null || !keys.handles(phase, is_target)) return false;
            return event.action == KeyAction.RELEASE
                ? keys.key_released(event)
                : keys.key_pressed(event);
        });

        var moves_focus =
            event.key == Key.TAB &&
            event.action != KeyAction.RELEASE &&
            (event.modifiers & ~Modifiers.SHIFT & ~Modifiers.CAPS_LOCK & ~Modifiers.NUM_LOCK) == 0;
        if (!handled && moves_focus) move_focus(Modifiers.SHIFT in event.modifiers);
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
                foreach (var press in presses) drag(press, event, x, y);
                break;

            case MouseAction.PRESS:
                hover(path, x, y);
                take_press(event.button);
                var press = new Press();
                press.button = event.button;
                press.path = without_root(path);
                presses.add(press);
                click(path, event, x, y, true);
                break;

            case MouseAction.RELEASE:
                var pressed = take_press(event.button);
                click(pressed != null ? with_root(pressed.path) : path, event, x, y, false);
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

    private void drag(Press press, MouseEvent event, int x, int y) {
        foreach (var target in with_root(press.path)) {
            int local_x, local_y;
            local(target, x, y, out local_x, out local_y);
            foreach (var controller in target.get_controllers()) {
                var click = controller as ClickController;
                if (click != null && click.accepts(press.button))
                    click.dragged(event, local_x, local_y);
            }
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
    // returns whether a handler stopped the event
    private static bool propagate(EventTarget[] path, Handler handler) {
        if (path.length == 0) return false;
        var target = path[path.length - 1];

        foreach (var item in path) {
            foreach (var controller in item.get_controllers()) {
                if (handler(controller, PropagationPhase.CAPTURE, item == target)) return true;
            }
        }

        for (int i = path.length - 1; i >= 0; i--) {
            foreach (var controller in path[i].get_controllers()) {
                if (handler(controller, PropagationPhase.BUBBLE, path[i] == target)) return true;
            }
        }
        return false;
    }

    public void focus_changed(Widget? old_focus, Widget? new_focus) {
        EventTarget[] old_path = old_focus != null ? path_to(old_focus) : new EventTarget[] {};
        EventTarget[] new_path = new_focus != null ? path_to(new_focus) : new EventTarget[] {};

        for (int i = old_path.length - 1; i >= 0; i--) {
            if (contains(new_path, old_path[i])) continue;
            foreach (var controller in old_path[i].get_controllers()) {
                (controller as FocusController)?.leave();
            }
        }
        foreach (var item in new_path) {
            if (contains(old_path, item)) continue;
            foreach (var controller in item.get_controllers()) {
                (controller as FocusController)?.enter();
            }
        }
    }

    // to the next focusable widget in tree order, or the previous one with `backwards`
    private void move_focus(bool backwards) {
        var chain = new GenericArray<Widget>();
        collect_focusable(root, chain);
        if (chain.length == 0) return;

        var current = -1;
        for (int i = 0; i < chain.length; i++) {
            if (chain[i] == root.focus_widget) current = i;
        }

        int next;
        if (current < 0) {
            next = backwards ? chain.length - 1 : 0;
        } else {
            next = (current + (backwards ? chain.length - 1 : 1)) % chain.length;
        }
        chain[next].grab_focus();
    }

    private static void collect_focusable(Widget widget, GenericArray<Widget> chain) {
        if (!widget.visible) return;
        if (widget.focusable) chain.add(widget);

        var container = widget as Container;
        if (container == null) return;
        foreach (var child in container.get_children()) {
            collect_focusable(child, chain);
        }
    }

    private void hover(EventTarget[] path, int x, int y) {
        var left = with_root(hovered);
        for (int i = left.length - 1; i >= 0; i--) {
            if (!contains(path, left[i])) leave(left[i]);
        }
        foreach (var target in path) {
            if (contains(left, target)) continue;

            int local_x, local_y;
            local(target, x, y, out local_x, out local_y);
            foreach (var controller in target.get_controllers()) {
                (controller as MotionController)?.enter(local_x, local_y);
            }
        }
        hovered = without_root(path);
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
