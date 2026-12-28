/**
 * Measures and places the children of the widget it is set on through
 * [property@Widget:layout-manager]. The widget has to be a [iface@Container].
 */
public abstract class Glyph.LayoutManager : Object {
    private unowned Widget? _widget;

    /**
     * The widget the layout manager is set on.
     */
    public Widget? widget {
        get { return _widget; }
    }

    internal void set_owner(Widget? widget) {
        _widget = widget;
    }

    /**
     * Measures the content box of `widget`.
     *
     * @param for_size the available size on the opposite axis, -1 if unknown
     */
    public abstract void measure(
        Widget widget,
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    );

    /**
     * Places the children of `widget` inside of its content box of the given size
     * by calling [method@Widget.allocate] on each of them.
     */
    public abstract void allocate(Widget widget, int width, int height);

    /**
     * Creates the object holding the settings `child` has in this layout, null
     * for layouts without any.
     */
    protected virtual LayoutChild? create_layout_child(Widget child) {
        return null;
    }

    /**
     * The settings `child` has in this layout, null for layouts without any. They
     * can be changed before `child` is added to the widget, and are lost when
     * another layout manager is asked for the settings of the same child.
     */
    public LayoutChild? get_layout_child(Widget child) {
        if (child.layout_child?.layout_manager != this) {
            child.layout_child = create_layout_child(child);
            child.layout_child?.set_manager(this);
        }
        return child.layout_child;
    }

    /**
     * To be called when a setting of the layout changed.
     */
    public void layout_changed() {
        _widget?.queue_resize();
    }

    internal static Widget[] visible_children(Widget widget) {
        Widget[] children = {};
        var container = widget as Container;
        if (container == null) return children;
        foreach (var child in container.get_children()) {
            if (child.visible) children += child;
        }
        return children;
    }

    internal static bool expands(Widget child, Orientation orientation) {
        return orientation == Orientation.HORIZONTAL ? child.hexpand : child.vexpand;
    }

    // hands out `available` cells, first up to the natural sizes and the rest to those that expand
    internal static void grow(int[] sizes, int[] naturals, bool[] expand, int available) {
        for (var grew = true; available > 0 && grew;) {
            grew = false;
            for (int i = 0; i < sizes.length && available > 0; i++) {
                if (sizes[i] < naturals[i]) {
                    sizes[i]++;
                    available--;
                    grew = true;
                }
            }
        }

        var n_expand = 0;
        foreach (var expands in expand) {
            if (expands) n_expand++;
        }
        for (int i = 0; i < sizes.length && n_expand > 0 && available > 0; i++) {
            if (!expand[i]) continue;
            var extra = available / n_expand;
            sizes[i] += extra;
            available -= extra;
            n_expand--;
        }
    }
}

/**
 * The settings of a widget in the [class@LayoutManager] of its parent, see
 * [method@LayoutManager.get_layout_child].
 */
public abstract class Glyph.LayoutChild : Object {
    // not a cycle, as layout managers do not hold on to widgets
    private LayoutManager? _layout_manager;

    public LayoutManager? layout_manager {
        get { return _layout_manager; }
    }

    internal void set_manager(LayoutManager manager) {
        _layout_manager = manager;
    }

    construct {
        notify.connect(() => _layout_manager?.layout_changed());
    }
}
