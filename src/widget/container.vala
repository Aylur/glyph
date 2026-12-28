/**
 * A widget that accepts children.
 */
public interface Glyph.Container : Widget {
    /**
     * The children in the order they are drawn.
     */
    public abstract List<Widget> get_children();

    /**
     * Adds `child` before the child `before`, or after all others when it is
     * null. A widget that is a child already is moved there.
     */
    public abstract void insert_child(Widget child, Widget? before = null);
    public abstract void remove_child(Widget child);
}

namespace Glyph {
    internal List<T> to_list<T>(GenericArray<T> items) {
        var list = new List<T>();
        for (int i = items.length - 1; i >= 0; i--) list.prepend(items[i]);
        return list;
    }
}
