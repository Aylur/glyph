/**
 * A root drawn below the shell prompt instead of on the alternate screen, as
 * tall as its content and at most as tall as the terminal. Children of
 * [property@Inline:static] are written above it and stay in the scrollback, and
 * the last frame stays on screen after closing.
 *
 * The frame starts on the line the cursor is on, which should be empty. Mouse
 * input is not reported, since the frame does not know where on screen it is.
 */
public class Glyph.Inline : Root {
    private InlineSurface inline_surface;
    private Static? _static;

    /**
     * Writes its children above the frame, once each.
     */
    public Static? @static {
        get { return _static; }
        set {
            if (_static == value) return;

            var keep_alive = value;
            (keep_alive?.parent as Container)?.remove_child(keep_alive);
            if (_static != null) _static.parent = null;
            _static = keep_alive;
            if (keep_alive != null) {
                keep_alive.parent = this;
                if (keep_alive.has_pending()) redraw();
            }
        }
    }

    public Inline(Application? application = null) {
        Object(application: application);
    }

    /**
     * Draws on `terminal` without being part of an application.
     */
    public Inline.for_terminal(Terminal terminal) {
        Object(terminal: terminal);
    }

    construct {
        inline_surface = new InlineSurface(this);
        set_surface(inline_surface);
    }

    // the static is not among the children, but it is removed like one when it moves elsewhere
    public override void remove_child(Widget child) {
        if (child == _static) {
            @static = null;
        } else {
            base.remove_child(child);
        }
    }

    internal void write_above(string lines) {
        inline_surface.above.append(lines);
        redraw();
    }

    internal void flush_static(StringBuilder sb) {
        _static?.flush(sb, terminal);
    }

    public override void dispose() {
        @static = null;
        base.dispose();
    }
}

internal class Glyph.InlineSurface : Surface {
    private unowned Inline root;

    // the row of the cursor counted from the top of the frame, which is all that is known
    // about where the frame is, so the cursor is only moved relative to it
    private int cursor_row = 0;
    private int height = 0;

    // written above the frame on the next full redraw
    public StringBuilder above = new StringBuilder();

    public InlineSurface(Inline root) {
        base(root.terminal);
        this.root = root;
    }

    public override bool fullscreen {
        get { return false; }
    }

    public override void enter() {
        cursor_row = 0;
        height = 0;
    }

    public override void leave(StringBuilder sb) {
        // the cursor goes below the frame so the shell prompt does not draw over it
        if (height > 0) {
            move_cursor(sb, 0, height - 1);
            sb.append("\x1b[0m\r\n");
        }
        cursor_row = height = 0;
    }

    public override void frame_size(out int width, out int height) {
        width = terminal.columns;
        int minimum, natural;
        root.measure(Orientation.VERTICAL, width, out minimum, out natural);
        height = natural.clamp(0, terminal.rows);
    }

    public override void clear_frame(StringBuilder sb) {
        move_cursor(sb, 0, 0);
        sb.append("\x1b[0m\x1b[J");
        root.flush_static(above);
        sb.append(above.str);
        above.truncate();

        int width;
        frame_size(out width, out height);
        // line feeds scroll the screen when the frame does not fit below the cursor
        if (height > 1) {
            for (int i = 1; i < height; i++) sb.append_c('\n');
            sb.append_printf("\x1b[%dA", height - 1);
        }
        cursor_row = 0;
    }

    public override void move_cursor(StringBuilder sb, int x, int y) {
        if (y > cursor_row) {
            sb.append_printf("\x1b[%dB", y - cursor_row);
        } else if (y < cursor_row) {
            sb.append_printf("\x1b[%dA", cursor_row - y);
        }
        sb.append_printf("\x1b[%dG", x + 1);
        cursor_row = y;
    }
}
