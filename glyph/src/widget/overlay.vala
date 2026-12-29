/**
 * Draws children on top of each other. The first child is at the bottom and
 * decides the size, the ones after it are placed over it by their
 * [property@Widget:halign] and [property@Widget:valign].
 *
 * Children only cover the cells they draw, and text without a background color
 * keeps the one below it.
 */
public class Glyph.Overlay : Container {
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
}
