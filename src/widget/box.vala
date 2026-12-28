/**
 * Arranges children in a single row or column with a [class@BoxLayout].
 */
public class Glyph.Box : Widget, Container {
    private GenericArray<Widget> children = new GenericArray<Widget>();

    private BoxLayout layout = new BoxLayout();

    [CCode (notify=false)]
    public Orientation orientation {
        get { return layout.orientation; }
        set {
            if (layout.orientation == value) return;
            layout.orientation = value;
            notify_property("orientation");
        }
    }

    [CCode (notify=false)]
    public int spacing {
        get { return layout.spacing; }
        set {
            if (layout.spacing == value) return;
            layout.spacing = value;
            notify_property("spacing");
        }
    }

    /**
     * Whether children all get the same size along [property@Box:orientation],
     * sharing the whole box no matter which of them expand. Cells left over go
     * to the first children.
     */
    [CCode (notify=false)]
    public bool homogeneous {
        get { return layout.homogeneous; }
        set {
            if (layout.homogeneous == value) return;
            layout.homogeneous = value;
            notify_property("homogeneous");
        }
    }

    public Box(Orientation orientation = Orientation.HORIZONTAL, int spacing = 0) {
        Object(orientation: orientation, spacing: spacing);
    }

    construct {
        layout_manager = layout;
    }

    public void append(Widget child) {
        insert_child(child);
    }

    public void prepend(Widget child) {
        insert_child(child, children.length > 0 ? children[0] : null);
    }

    public void remove(Widget child) {
        remove_child(child);
    }

    public void insert_child(Widget child, Widget? before = null) {
        if (child == before) return;
        if (before != null && before.parent != this) {
            critical("insert_child: `before` is not a child of this box");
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
