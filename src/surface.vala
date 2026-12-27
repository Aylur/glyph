/**
 * Where a [class@Root] places its frames on the terminal. Kept out of the
 * class hierarchy so these hooks do not become part of the public API.
 */
internal abstract class Glyph.Surface {
    public Terminal terminal { get; private set; }

    protected Surface(Terminal terminal) {
        this.terminal = terminal;
    }

    public abstract void enter() throws TerminalError;
    public abstract void leave();
    public abstract void frame_size(out int width, out int height);

    /**
     * Appends what is needed before drawing every cell of a frame from scratch.
     */
    public abstract void clear_frame(StringBuilder sb);

    /**
     * Appends the sequence moving the cursor to a cell of the frame.
     */
    public abstract void move_cursor(StringBuilder sb, int x, int y);
}
