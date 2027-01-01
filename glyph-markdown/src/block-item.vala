namespace GlyphMarkdown {
    // shared by the items of a document, which can outlive its widget
    internal class Factories : Object {
        public InlineFactory? inline_factory;
        public BlockFactory? block_factory;

        public Glyph.Widget? create_block(BlockItem item) {
            return block_factory != null ? block_factory(item) : item.create_default();
        }

        public Glyph.Span? create_inline(InlineItem item) {
            return inline_factory != null ? inline_factory(item) : item.create_default();
        }
    }

    private Glyph.Style gray() {
        return new Glyph.Style(new Glyph.PaletteColor.ansi(BRIGHT_BLACK));
    }
}

/**
 * A block of a Markdown document, such as a paragraph or a list.
 */
public abstract class GlyphMarkdown.BlockItem : Object {
    private WeakRef _parent;

    internal Factories factories;

    /**
     * The block this one is inside of, null at the top level.
     */
    public BlockItem? parent {
        owned get { return (BlockItem?)_parent.get(); }
    }

    internal void set_parent(BlockItem? parent) {
        _parent.set(parent);
    }

    /**
     * Creates the widget shown without a [callback@BlockFactory]. Items inside of this
     * one still go through the factories.
     */
    public abstract Glyph.Widget create_default();
}

/**
 * A block of text.
 */
public abstract class GlyphMarkdown.TextItem : BlockItem {
    internal GenericArray<InlineItem> inlines = new GenericArray<InlineItem>();

    /**
     * The text without markup.
     */
    public string content {
        owned get {
            var sb = new StringBuilder();
            foreach (var item in inlines) sb.append(item.content);
            return sb.str;
        }
    }

    /**
     * Creates a wrapping text with a span for each [class@InlineItem]. Spans show
     * `style` where their own has nothing set.
     */
    public Glyph.Text create_text(Glyph.Style? style = null) {
        var text = new Glyph.Text() { style = style, wrap = true };
        foreach (var item in inlines) {
            var span = factories.create_inline(item);
            if (span == null) continue;
            if (span.style != null) span.style = span.style.over(style);
            text.append(span);
        }
        return text;
    }
}

public class GlyphMarkdown.ParagraphItem : TextItem {
    internal ParagraphItem() {}

    public override Glyph.Widget create_default() {
        return create_text();
    }
}

public class GlyphMarkdown.HeadingItem : TextItem {
    /**
     * From 1 to 6.
     */
    public int level { get; internal set; }

    internal HeadingItem() {}

    public override Glyph.Widget create_default() {
        Glyph.Color? color = null;
        if (level == 1) color = new Glyph.PaletteColor.ansi(MAGENTA);
        if (level == 2) color = new Glyph.PaletteColor.ansi(BLUE);
        return create_text(new Glyph.Style(color, null, BOLD));
    }
}

/**
 * A block made of other blocks.
 */
public abstract class GlyphMarkdown.ContainerItem : BlockItem {
    internal GenericArray<BlockItem> children = new GenericArray<BlockItem>();

    /**
     * Creates the widgets of the blocks inside of this one.
     */
    public Glyph.Widget[] create_children() {
        Glyph.Widget[] widgets = {};
        foreach (var child in children) {
            var widget = factories.create_block(child);
            if (widget != null) widgets += widget;
        }
        return widgets;
    }

    internal Glyph.Box create_box(int spacing) {
        var box = new Glyph.Box(VERTICAL, spacing);
        foreach (var child in create_children()) box.append(child);
        return box;
    }
}

public class GlyphMarkdown.QuoteItem : ContainerItem {
    internal QuoteItem() {}

    public override Glyph.Widget create_default() {
        var box = create_box(1);
        box.border = new Glyph.Border.single(gray(), LEFT);
        box.padding = new Glyph.Edges(0, 0, 0, 1);
        return box;
    }
}

/**
 * A list, whose children are [class@ListEntryItem]s.
 */
public class GlyphMarkdown.ListItem : ContainerItem {
    public bool ordered { get; internal set; }

    /**
     * The number of the first entry of an ordered list.
     */
    public uint start { get; internal set; }

    /**
     * How many lists this one is inside of.
     */
    public int depth { get; internal set; }

    /**
     * Whether the entries are written without blank lines between them.
     */
    public bool tight { get; internal set; }

    internal ListItem() {}

    public override Glyph.Widget create_default() {
        return create_box(tight ? 0 : 1);
    }
}

public enum GlyphMarkdown.TaskState {
    /**
     * The entry is not a task.
     */
    NONE,
    UNCHECKED,
    CHECKED,
}

/**
 * An entry of a [class@ListItem].
 */
public class GlyphMarkdown.ListEntryItem : ContainerItem {
    private const string[] BULLETS = { "•", "◦", "▪" };

    /**
     * The position in the list, starting from 0.
     */
    public int index { get; internal set; }

    public TaskState task { get; internal set; }

    internal ListEntryItem() {}

    private static string number(ListItem list, uint index) {
        return "%u.".printf(list.start + index);
    }

    private string marker(ListItem? list) {
        if (task != NONE) return task == CHECKED ? "☑" : "☐";
        if (list == null) return BULLETS[0];
        if (list.ordered) return number(list, index);
        return BULLETS[list.depth % BULLETS.length];
    }

    public override Glyph.Widget create_default() {
        var list = parent as ListItem;
        var text = new Glyph.Text() { style = gray(), halign = END };
        text.append(new Glyph.Span(marker(list)));

        // as wide as the longest number, so the content of all entries lines up
        var column = new Glyph.Box(VERTICAL);
        column.width_request = list != null && list.ordered
            ? number(list, list.children.length - 1).length
            : 1;
        column.append(text);

        var content = create_box(list == null || list.tight ? 0 : 1);
        content.hexpand = true;

        var box = new Glyph.Box(HORIZONTAL, 1);
        box.append(column);
        box.append(content);
        return box;
    }
}

public class GlyphMarkdown.CodeItem : BlockItem {
    public string content { get; internal set; default = ""; }

    /**
     * The language written after the opening fence, null when there is none.
     */
    public string? language { get; internal set; }

    internal CodeItem() {}

    public override Glyph.Widget create_default() {
        var text = new Glyph.Text() {
            border = new Glyph.Border.rounded(gray()),
            padding = new Glyph.Edges.symmetric(1, 0),
        };
        text.append(new Glyph.Span(content));
        return text;
    }
}

/**
 * A line between blocks.
 */
public class GlyphMarkdown.RuleItem : BlockItem {
    internal RuleItem() {}

    public override Glyph.Widget create_default() {
        return new Glyph.Separator() { style = gray() };
    }
}

/**
 * A cell of a [class@TableItem].
 */
public class GlyphMarkdown.TableCellItem : TextItem {
    /**
     * The row of the cell. 0 is the header.
     */
    public int row { get; internal set; }

    public int column { get; internal set; }

    /**
     * The alignment of the column: `CENTER`, `END`, or `FILL` for left aligned ones and
     * those without an alignment.
     */
    public Glyph.Align align { get; internal set; default = FILL; }

    internal TableCellItem() {}

    public override Glyph.Widget create_default() {
        var text = create_text(row == 0 ? new Glyph.Style(null, null, BOLD) : null);
        text.padding = new Glyph.Edges.symmetric(1, 0);
        text.halign = align;
        if (align == CENTER) text.justify = CENTER;
        if (align == END) text.justify = RIGHT;
        return text;
    }
}

/**
 * A table. To lay it out differently, attach a widget for each of its cells to a
 * [class@Glyph.Grid].
 */
public class GlyphMarkdown.TableItem : BlockItem {
    internal GenericArray<TableCellItem> cells = new GenericArray<TableCellItem>();

    internal TableItem() {}

    /**
     * The cells from left to right and top to bottom, starting with the header.
     */
    public TableCellItem[] get_cells() {
        return cells.data;
    }

    public override Glyph.Widget create_default() {
        var grid = new Glyph.Grid() {
            lines = new Glyph.Border.rounded(gray()),
            inner_lines = HEADER | COLUMNS,
            halign = START,
        };
        foreach (var cell in cells) {
            var widget = factories.create_block(cell);
            if (widget != null) grid.attach(widget, cell.column, cell.row);
        }
        return grid;
    }
}
