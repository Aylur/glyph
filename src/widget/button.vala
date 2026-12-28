/**
 * A widget with a single child that can be clicked, with the left mouse button
 * or by pressing Enter or Space while it has the focus.
 *
 * It has no look of its own; [property@Button:hovered],
 * [property@Button:pressed] and [property@Widget:has-focus] are there to style
 * its border and child by.
 */
public class Glyph.Button : Widget, Container {
    private Widget? _child;

    public Widget? child {
        get { return _child; }
        set {
            if (_child == value) return;

            // the old parent may hold the only reference
            var keep_alive = value;
            if (keep_alive != null && keep_alive.parent != null)
                keep_alive.parent.remove_child(keep_alive);
            if (_child != null) _child.parent = null;
            _child = keep_alive;
            if (keep_alive != null) keep_alive.parent = this;
        }
    }

    /**
     * Whether the pointer is over the button.
     */
    public bool hovered { get; private set; }

    /**
     * Whether the button is held down with the mouse. Moving the pointer off
     * the button before releasing it cancels the click.
     */
    public bool pressed { get; private set; }

    public signal void clicked();

    construct {
        focusable = true;
        layout_manager = new BinLayout();

        var click = new ClickController();
        click.button = MouseButton.LEFT;
        click.pressed.connect(on_pressed);
        click.released.connect(on_released);
        add_controller(click);

        var motion = new MotionController();
        motion.enter.connect(on_enter);
        motion.leave.connect(on_leave);
        add_controller(motion);

        var keys = new KeyController();
        // keys for a focusable widget inside of the button do not click it
        keys.propagation_phase = PropagationPhase.TARGET;
        keys.key_pressed.connect(on_key);
        add_controller(keys);
    }

    public void insert_child(Widget child, Widget? before = null) {
        this.child = child;
    }

    public void remove_child(Widget child) {
        if (_child == child) this.child = null;
    }

    public List<Widget> get_children() {
        var children = new List<Widget>();
        if (_child != null) children.append(_child);
        return children;
    }

    private bool on_pressed(MouseEvent event, int x, int y) {
        grab_focus();
        pressed = true;
        return true;
    }

    private bool on_released(MouseEvent event, int x, int y) {
        var click = pressed && contains(x, y);
        pressed = false;
        if (click) clicked();
        return true;
    }

    private void on_enter(int x, int y) {
        hovered = true;
    }

    private void on_leave() {
        hovered = false;
        pressed = false;
    }

    private bool on_key(KeyEvent event) {
        var modifiers = event.modifiers & ~(Modifiers.CAPS_LOCK | Modifiers.NUM_LOCK);
        var space = event.key == Key.CHARACTER && event.codepoint == ' ';
        if (modifiers != Modifiers.NONE || (event.key != Key.ENTER && !space)) return false;

        // holding the key down clicks once
        if (event.action == KeyAction.PRESS)
            clicked();
        return true;
    }

    public override void dispose() {
        child = null;
        base.dispose();
    }
}
