/**
 * A widget with children. They are measured and placed by its
 * [property@Widget:layout-manager], without which they take no space.
 */
public class Glyph.Container : Widget {
    private GenericArray<Widget> children = new GenericArray<Widget>();

    // the child of containers that only have one
    internal Widget? first_child {
        get { return children.length > 0 ? children[0] : null; }
    }

    /**
     * The children in the order they are drawn, each on top of the ones before it.
     */
    public virtual List<Widget> get_children() {
        return to_list<Widget>(children);
    }

    /**
     * Adds `child` before the child `before`, or after all others when it is
     * null. A widget that is a child already is moved there.
     */
    public virtual void insert_child(Widget child, Widget? before = null) {
        if (child == before) return;
        if (before != null && before.parent != this) {
            critical("insert_child: `before` is not a child of this %s", get_type().name());
            return;
        }

        // the old parent may hold the only reference
        var keep_alive = child;
        if (child.parent == this) {
            children.remove(child);
        } else {
            (child.parent as Container)?.remove_child(child);
        }

        uint index = children.length;
        if (before != null) children.find(before, out index);
        children.insert((int)index, keep_alive);
        keep_alive.parent = this;
        queue_resize();
    }

    public virtual void remove_child(Widget child) {
        if (child.parent != this) return;

        // the array may hold the only reference, so the parent is cleared first
        child.parent = null;
        children.remove(child);
    }

    // makes `child` the only one, for containers that override the functions above in terms of it
    internal void replace_child(Widget? child) {
        if (first_child == child) return;

        // the old parent may hold the only reference
        var keep_alive = child;
        (keep_alive?.parent as Container)?.remove_child(keep_alive);
        if (first_child != null) {
            first_child.parent = null;
            children.remove_index(0);
        }
        if (keep_alive == null) return;
        children.add(keep_alive);
        keep_alive.parent = this;
    }

    protected override void snapshot(Canvas canvas) {
        foreach (var child in get_children()) snapshot_child(child, canvas);
    }

    public override void dispose() {
        // not through `remove_child()`, which GJS cannot run during garbage collection
        while (children.length > 0) {
            var child = children.steal_index(children.length - 1);
            if (child.parent == this) child.parent = null;
        }
        base.dispose();
    }
}

namespace Glyph {
    internal List<T> to_list<T>(GenericArray<T> items) {
        var list = new List<T>();
        for (int i = items.length - 1; i >= 0; i--) list.prepend(items[i]);
        return list;
    }
}
