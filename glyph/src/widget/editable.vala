/**
 * A widget with editable text. It shows the terminal cursor while it has focus.
 */
public interface Glyph.Editable : Widget {
    /**
     * The position of the cursor relative to the content box. Returns false to hide the
     * cursor. Call [method@Widget.queue_draw] when it moves.
     */
    public abstract bool get_cursor_position(out int x, out int y);
}
