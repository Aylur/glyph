/**
 * Arranges children in a row or column with a [class@BoxLayout], or in several with
 * [property@Box:wrap].
 */
public class Glyph.Box : Container, Orientable {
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

    /**
     * The cells between children, and between lines with [property@Box:wrap].
     */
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
     * Whether children all get the same size along [property@Orientable:orientation]. They
     * then fill the box whether or not they expand, and the first children get the
     * leftover cells.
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

    /**
     * Whether children that do not fit at their natural size go on a new line. Children
     * expand within their line, and a line expands when one of its children does across
     * [property@Orientable:orientation].
     */
    [CCode (notify=false)]
    public bool wrap {
        get { return layout.wrap; }
        set {
            if (layout.wrap == value) return;
            layout.wrap = value;
            notify_property("wrap");
        }
    }

    public Box(Orientation orientation = HORIZONTAL, int spacing = 0) {
        Object(orientation: orientation, spacing: spacing);
    }

    construct {
        layout_manager = layout;
    }

    public void append(Widget child) {
        insert_child(child);
    }

    public void prepend(Widget child) {
        insert_child(child, first_child);
    }

    public void remove(Widget child) {
        remove_child(child);
    }
}
