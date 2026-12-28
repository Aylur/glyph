/**
 * Writes its children above the frame of the [class@Inline] it is set on,
 * where they stay in the scrollback and are never drawn again. A child is
 * written once, on the frame after it is first added; removing it or adding
 * it again writes nothing.
 */
public class Glyph.Static : Widget, Container {
    private const string WRITTEN = "glyph-static-written";

    private GenericArray<Widget> children = new GenericArray<Widget>();
    // added since the last frame, written on the next one
    private GenericArray<Widget> pending = new GenericArray<Widget>();

    public void append(Widget child) {
        insert_child(child);
    }

    public void remove(Widget child) {
        remove_child(child);
    }

    public void insert_child(Widget child, Widget? before = null) {
        if (child == before) return;
        if (before != null && before.parent != this) {
            critical("insert_child: `before` is not a child of this static");
            return;
        }

        // the old parent may hold the only reference
        var keep_alive = child;
        if (child.parent == this) {
            children.remove(child);
        } else {
            child.parent?.remove_child(child);
        }

        uint index = children.length;
        if (before != null) children.find(before, out index);
        children.insert((int)index, keep_alive);
        keep_alive.parent = this;

        if (keep_alive.get_data<bool>(WRITTEN)) return;
        keep_alive.set_data<bool>(WRITTEN, true);
        pending.add(keep_alive);
        (parent as Inline)?.redraw();
    }

    public void remove_child(Widget child) {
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

        // the array may hold the only reference, so the parent is cleared first
        child.parent = null;
        children.remove(child);
    }

    public List<Widget> get_children() {
        return to_list<Widget>(children);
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

    protected override void snapshot(Canvas canvas) {}

    public override void dispose() {
        while (children.length > 0) {
            var child = children[children.length - 1];
            remove_child(child);
            // still there when its parent was set to something else
            children.remove(child);
        }
        base.dispose();
    }
}
