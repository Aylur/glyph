/**
 * Creates the span of an item, null to leave it out. Return
 * [method@InlineItem.create_default] for items that need no customization.
 */
public delegate Glyph.Span? GlyphMarkdown.InlineFactory(InlineItem item);

/**
 * Creates the widget of an item, null to leave it out. Check the type of the item to
 * tell blocks apart, and return [method@BlockItem.create_default] for those that need
 * no customization.
 */
public delegate Glyph.Widget? GlyphMarkdown.BlockFactory(BlockItem item);

/**
 * Shows Markdown. Supports [[https://commonmark.org|CommonMark]] along with tables,
 * task lists, strikethrough and links without markup. HTML is shown as text.
 *
 * All widgets are created again when [property@Markdown:content] or a factory changes.
 */
public class GlyphMarkdown.Markdown : Glyph.Container {
    private Glyph.BoxLayout layout = new Glyph.BoxLayout(VERTICAL, 1);
    private Factories factories = new Factories();
    private GenericArray<BlockItem> items = new GenericArray<BlockItem>();

    public string content { get; set; default = ""; }

    /**
     * The empty lines between the blocks at the top level.
     */
    [CCode (notify=false)]
    public int spacing {
        get { return layout.spacing; }
        set {
            if (layout.spacing == value) return;
            layout.spacing = value;
            notify_property("spacing");
        }
    }

    public Markdown(string content = "") {
        Object(content: content);
    }

    construct {
        layout_manager = layout;
        notify["content"].connect(() => {
            items = Parser.parse(content, factories);
            rebuild();
        });
    }

    /**
     * Sets what creates the spans of text, null for the default look.
     */
    public void set_inline_factory(owned InlineFactory? factory) {
        factories.inline_factory = (owned)factory;
        rebuild();
    }

    /**
     * Sets what creates the widgets of blocks, null for the default look.
     */
    public void set_block_factory(owned BlockFactory? factory) {
        factories.block_factory = (owned)factory;
        rebuild();
    }

    private void rebuild() {
        foreach (var child in get_children()) remove_child(child);
        foreach (var item in items) {
            var widget = factories.create_block(item);
            if (widget != null) base.insert_child(widget);
        }
    }

    public override void insert_child(Glyph.Widget child, Glyph.Widget? before = null) {
        critical("insert_child: the children of a %s come from its content", get_type().name());
    }
}
