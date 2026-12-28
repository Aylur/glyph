/**
 * Arranges children in a single row or column.
 */
public class Glyph.Box : Widget, Container {
    private GenericArray<Widget> children = new GenericArray<Widget>();

    public Orientation orientation { get; set; }
    public int spacing { get; set; }

    /**
     * Whether children all get the same size along [property@Box:orientation],
     * sharing the whole box no matter which of them expand. Cells left over go
     * to the first children.
     */
    public bool homogeneous { get; set; }

    public Box(Orientation orientation = Orientation.HORIZONTAL, int spacing = 0) {
        Object(orientation: orientation, spacing: spacing);
    }

    construct {
        notify["orientation"].connect(() => queue_resize());
        notify["spacing"].connect(() => queue_resize());
        notify["homogeneous"].connect(() => queue_resize());
    }

    public void append(Widget child) {
        insert_child(get_last_child(), child);
    }

    public void prepend(Widget child) {
        insert_child(null, child);
    }

    public void remove(Widget child) {
        remove_child(child);
    }

    public void insert_child(Widget? after, Widget child) {
        if (child == after) return;
        if (after != null && after.parent != this) {
            critical("insert_child: `after` is not a child of this box");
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

    private Widget[] visible_children() {
        Widget[] visible = {};
        foreach (var child in children) {
            if (child.visible) visible += child;
        }
        return visible;
    }

    private bool expands(Widget child) {
        return orientation == Orientation.HORIZONTAL ? child.hexpand : child.vexpand;
    }

    // `cross` is the size on the other axis, -1 if unknown
    private int[] distribute(Widget[] children, int size, int cross) {
        var sizes = new int[children.length];
        var naturals = new int[children.length];
        var available = size - spacing * int.max(0, children.length - 1);

        if (homogeneous) {
            available = int.max(0, available);
            for (int i = 0; i < children.length; i++) {
                sizes[i] = available / (children.length - i);
                if (available % (children.length - i) > 0) sizes[i]++;
                available -= sizes[i];
            }
            return sizes;
        }

        for (int i = 0; i < children.length; i++) {
            children[i].measure(orientation, cross, out sizes[i], out naturals[i]);
            available -= sizes[i];
        }

        for (var grew = true; available > 0 && grew;) {
            grew = false;
            for (int i = 0; i < children.length && available > 0; i++) {
                if (sizes[i] < naturals[i]) {
                    sizes[i]++;
                    available--;
                    grew = true;
                }
            }
        }

        int n_expand = 0;
        foreach (var child in children) {
            if (expands(child)) n_expand++;
        }

        for (int i = 0; i < children.length && n_expand > 0 && available > 0; i++) {
            if (!expands(children[i])) continue;
            var extra = available / n_expand;
            sizes[i] += extra;
            available -= extra;
            n_expand--;
        }

        return sizes;
    }

    protected override void measure_content(
        Orientation measured,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
        var children = visible_children();
        if (children.length == 0) return;

        if (measured == orientation) {
            foreach (var child in children) {
                int cmin, cnat;
                child.measure(measured, for_size, out cmin, out cnat);
                if (homogeneous) {
                    minimum = int.max(minimum, cmin);
                    natural = int.max(natural, cnat);
                } else {
                    minimum += cmin;
                    natural += cnat;
                }
            }
            if (homogeneous) {
                minimum *= children.length;
                natural *= children.length;
            }
            var gaps = spacing * (children.length - 1);
            minimum += gaps;
            natural += gaps;
            return;
        }

        int[]? sizes = for_size >= 0 ? distribute(children, for_size, -1) : null;
        for (int i = 0; i < children.length; i++) {
            int cmin, cnat;
            children[i].measure(measured, sizes != null ? sizes[i] : -1, out cmin, out cnat);
            minimum = int.max(minimum, cmin);
            natural = int.max(natural, cnat);
        }
    }

    protected override void allocate_content(int width, int height) {
        var children = visible_children();
        var horizontal = orientation == Orientation.HORIZONTAL;
        var sizes = distribute(children, horizontal ? width : height, horizontal ? height : width);

        int pos = 0;
        for (int i = 0; i < children.length; i++) {
            if (horizontal) {
                children[i].allocate(pos, 0, sizes[i], height);
            } else {
                children[i].allocate(0, pos, width, sizes[i]);
            }
            pos += sizes[i] + spacing;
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
