/**
 * Limits the size of its child in one direction with a [class@ClampLayout], such
 * as to keep lines of text short in a wide terminal. The child fills the clamp up
 * to [property@Clamp:maximum-size] and is in the middle of it beyond that. Put a
 * clamp into another one to limit both directions.
 */
public class Glyph.Clamp : Container {
    private ClampLayout layout = new ClampLayout();

    public Widget? child {
        get { return first_child; }
        set { replace_child(value); }
    }

    /**
     * The direction the size is limited in.
     */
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
     * The size in cells the child gets at most, -1 for no limit. A child with a
     * larger minimum size gets that instead.
     */
    [CCode (notify=false)]
    public int maximum_size {
        get { return layout.maximum_size; }
        set {
            if (layout.maximum_size == value) return;
            layout.maximum_size = value;
            notify_property("maximum-size");
        }
    }

    construct {
        layout_manager = layout;
    }

    public override void insert_child(Widget child, Widget? before = null) {
        this.child = child;
    }

    public override void remove_child(Widget child) {
        if (this.child == child) this.child = null;
    }
}
