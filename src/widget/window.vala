/**
 * A root filling the whole terminal on the alternate screen.
 */
public class Glyph.Window : Root {
    public Window(Application? application = null) {
        Object(application: application);
    }

    /**
     * Draws on `terminal` without being part of an application.
     */
    public Window.for_terminal(Terminal terminal) {
        Object(terminal: terminal);
    }

    construct {
        set_surface(new FullscreenSurface(terminal));
    }
}

internal class Glyph.FullscreenSurface : Surface {
    public FullscreenSurface(Terminal terminal) {
        base(terminal);
    }

    public override bool fullscreen {
        get { return true; }
    }

    public override void frame_size(out int width, out int height) {
        width = terminal.columns;
        height = terminal.rows;
    }

    public override void clear_frame(StringBuilder sb) {
        sb.append("\x1b[0m\x1b[2J");
    }

    public override void move_cursor(StringBuilder sb, int x, int y) {
        sb.append_printf("\x1b[%d;%dH", y + 1, x + 1);
    }
}
