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

    construct {
        layout_manager = new OverlayLayout();
    }

    /**
     * Adds `child` on top of the others.
     */
    public void append(Widget child) {
        insert_child(child);
    }

    public void remove(Widget child) {
        remove_child(child);
    }

    public void insert_child(Widget child, Widget? before = null) {
        if (child == before) return;
        if (before != null && before.parent != this) {
            critical("insert_child: `before` is not a child of this overlay");
            return;
        }

        // the old parent may hold the only reference
        var keep_alive = child;
        if (child.parent == this) {
            children.remove(child);
        } else {
            child.parent?.remove_child(child);
        }

        uint index = children.length;
        if (before != null) children.find(before, out index);
        children.insert((int)index, keep_alive);
        keep_alive.parent = this;
        queue_resize();
    }

    public void remove_child(Widget child) {
        if (child.parent != this) return;

        // the array may hold the only reference, so the parent is cleared first
        child.parent = null;
        children.remove(child);
    }

    public List<Widget> get_children() {
        return to_list<Widget>(children);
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
