/**
 * Writes its children above the frame of the [class@Inline] it is set on,
 * where they stay in the scrollback and are never drawn again. A child is
 * written once, on the frame after it is first added; removing it or adding
 * it again writes nothing.
 */
public class Glyph.Static : Container {
    private const string WRITTEN = "glyph-static-written";

    // added since the last frame, written on the next one
    private GenericArray<Widget> pending = new GenericArray<Widget>();

    public void append(Widget child) {
        insert_child(child);
    }

    public void remove(Widget child) {
        remove_child(child);
    }

    public override void insert_child(Widget child, Widget? before = null) {
        base.insert_child(child, before);
        if (child.parent != this || child.get_data<bool>(WRITTEN)) return;

        child.set_data<bool>(WRITTEN, true);
        pending.add(child);
        (parent as Inline)?.redraw();
    }

    public override void remove_child(Widget child) {
        if (child.parent != this) return;

        var inline = parent as Inline;
        if (pending.remove(child)) {
            if (inline != null) {
                // written right away, since it is measured with the terminal of the root it leaves
                inline.write_above(render(child, inline.terminal));
            } else {
                // never written, so adding it again writes it
                child.set_data<bool>(WRITTEN, false);
            }
        }

        base.remove_child(child);
    }

    internal bool has_pending() {
        return pending.length > 0;
    }

    internal void flush(StringBuilder sb, Terminal terminal) {
        foreach (var child in pending) sb.append(render(child, terminal));
        pending.remove_range(0, pending.length);
    }

    // the lines `widget` takes at the width of the terminal, each ending in a newline
    private static string render(Widget widget, Terminal terminal) {
        var sb = new StringBuilder();
        // reset before the line feed, which fills a new line with the current background
        foreach (var line in Terminal.render_lines(widget, terminal.columns, terminal))
            sb.append(line + "\r\n");
        return sb.str;
    }

    protected override void measure_content(
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
    }

    protected override void allocate_content(int width, int height) {}

    protected override void draw_content(Canvas canvas) {}

    public override void dispose() {
        // those not written yet can still be written by another static
        foreach (var child in get_children())
            remove_child(child);
        base.dispose();
    }
}
