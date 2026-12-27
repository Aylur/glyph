/**
 * A widget the user edits, which shows the terminal cursor while it has focus.
 */
public interface Glyph.Editable : Widget {
    /**
     * Where the cursor goes, relative to the content box. Returns false when
     * there is no cursor to show. Call [method@Widget.queue_draw] when it moves.
     */
    public abstract bool get_cursor_position(out int x, out int y);
}
