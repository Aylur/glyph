/**
 * A widget that accepts children.
 */
public interface Glyph.Container : Widget {
    public abstract void insert_child(Widget? after, Widget child);
    public abstract void remove_child(Widget child);
    public abstract Widget? get_first_child();
    public abstract Widget? get_last_child();

    /**
     * The child after `child`, which is drawn on top of it.
     */
    public abstract Widget? get_next_child(Widget child);

    /**
     * The child before `child`, which is drawn below it.
     */
    public abstract Widget? get_prev_child(Widget child);
}
