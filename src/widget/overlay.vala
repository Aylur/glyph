/**
 * Draws children on top of each other. The first child is at the bottom and
 * decides the size, the ones after it are placed over it by their
 * [property@Widget:halign] and [property@Widget:valign].
 *
 * Children only cover the cells they draw, and text without a background color
 * keeps the one below it.
 */
public class Glyph.Overlay : Widget, Container {
    private GenericArray<Widget> children = new GenericArray<Widget>();

    public Overlay() {
        Object();
    }

    /**
     * Adds `child` on top of the others.
     */
    public void append(Widget child) {
        insert_child(get_last_child(), child);
    }

    public void remove(Widget child) {
        remove_child(child);
    }

    public void insert_child(Widget? after, Widget child) {
        if (child == after) return;
        if (after != null && after.parent != this) {
            critical("insert_child: `after` is not a child of this overlay");
            return;
        }

        // the old parent may hold the only reference
        var keep_alive = child;
        if (child.parent == this) {
            children.remove(child);
        } else {
            child.parent?.remove_child(child);
        }

        uint index = 0;
        if (after != null) children.find(after, out index);
        children.insert(after == null ? 0 : (int)index + 1, keep_alive);
        keep_alive.parent = this;
        queue_resize();
    }

    public void remove_child(Widget child) {
        if (child.parent != this) return;

        // the array may hold the only reference, so the parent is cleared first
        child.parent = null;
        children.remove(child);
    }

    public Widget? get_first_child() {
        return children.length > 0 ? children[0] : null;
    }

    public Widget? get_last_child() {
        return children.length > 0 ? children[children.length - 1] : null;
    }

    public Widget? get_next_child(Widget child) {
        uint index;
        if (!children.find(child, out index) || index + 1 >= children.length) return null;
        return children[index + 1];
    }

    public Widget? get_prev_child(Widget child) {
        uint index;
        if (!children.find(child, out index) || index == 0) return null;
        return children[index - 1];
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        if (children.length > 0) {
            children[0].measure(orientation, for_size, out minimum, out natural);
        } else {
            minimum = natural = 0;
        }
    }

    protected override void allocate_content(int width, int height) {
        foreach (var child in children) {
            if (child.visible) child.allocate(0, 0, width, height);
        }
    }

    protected override void snapshot(Canvas canvas) {
        foreach (var child in children) {
            snapshot_child(child, canvas);
        }
    }

    public override void dispose() {
        while (children.length > 0) {
            var child = children[0];
            remove_child(child);
            // still there when its parent was set to something else
            children.remove(child);
        }
        base.dispose();
    }
}
