// Turns the events of md4c into items.
internal class GlyphMarkdown.Parser {
    private Factories factories;
    private GenericArray<BlockItem> blocks = new GenericArray<BlockItem>();
    private GenericArray<BlockItem> open = new GenericArray<BlockItem>();
    private StringBuilder code = new StringBuilder();
    private int row = -1;
    private int column = -1;

    // how many spans of each type are open, since they can be inside one of the same type
    private int bold = 0;
    private int italic = 0;
    private int strikethrough = 0;
    private int inline_code = 0;
    private string? link = null;
    // the innermost image is last
    private GenericArray<string> images = new GenericArray<string>();
    private bool image_has_text = false;

    private Parser(Factories factories) {
        this.factories = factories;
    }

    public static GenericArray<BlockItem> parse(string content, Factories factories) {
        var parser = new Parser(factories);
        var callbacks = Md4c.Parser() {
            flags = NOHTML | PERMISSIVEAUTOLINKS | STRIKETHROUGH | TABLES | TASKLISTS,
            enter_block = (type, detail, data) => {
                ((Parser)data).enter_block(type, detail);
                return 0;
            },
            leave_block = (type, detail, data) => {
                ((Parser)data).leave_block(type);
                return 0;
            },
            enter_span = (type, detail, data) => {
                ((Parser)data).enter_span(type, detail);
                return 0;
            },
            leave_span = (type, detail, data) => {
                ((Parser)data).leave_span(type);
                return 0;
            },
            text = (type, text, size, data) => {
                ((Parser)data).add_text(type, slice(text, size));
                return 0;
            },
        };
        if (Md4c.parse(content, content.length, &callbacks, parser) != 0)
            critical("parsing the Markdown failed");
        return parser.blocks;
    }

    // strings of md4c do not end with a null byte
    private static string slice(char* text, uint size) {
        return ((string)text).substring(0, size);
    }

    private static string text_of(Md4c.TextType type, string text) {
        switch (type) {
            case NULLCHAR:
                return "\xef\xbf\xbd";
            case BR:
                return "\n";
            case SOFTBR:
                return " ";
            case ENTITY:
                return Entity.decode(text);
            default:
                return text;
        }
    }

    private static string? attribute(Md4c.Attribute attribute) {
        if (attribute.text == null) return null;
        var sb = new StringBuilder();
        for (int i = 0; attribute.substr_offsets[i] < attribute.size; i++) {
            var start = attribute.substr_offsets[i];
            var part = slice(attribute.text + start, attribute.substr_offsets[i + 1] - start);
            sb.append(text_of(attribute.substr_types[i], part));
        }
        return sb.str;
    }

    private BlockItem? innermost() {
        return open.length > 0 ? open[open.length - 1] : null;
    }

    private void push(BlockItem item) {
        var parent = innermost();
        item.factories = factories;
        item.set_parent(parent);
        if (parent is TableItem) {
            ((TableItem)parent).cells.add((TableCellItem)item);
        } else if (parent != null) {
            ((ContainerItem)parent).children.add(item);
        } else {
            blocks.add(item);
        }
        open.add(item);
    }

    private void pop() {
        open.remove_index(open.length - 1);
    }

    // entries of tight lists have text without a paragraph around it
    private void close_implicit_paragraph() {
        if (innermost() is ParagraphItem) pop();
    }

    private void push_list(bool ordered, uint start, bool tight) {
        var depth = 0;
        foreach (var item in open) {
            if (item is ListItem) depth++;
        }
        push(new ListItem() { ordered = ordered, start = start, tight = tight, depth = depth });
    }

    private void enter_block(Md4c.BlockType type, void* detail) {
        close_implicit_paragraph();
        switch (type) {
            case QUOTE:
                push(new QuoteItem());
                break;
            case UL:
                push_list(false, 0, ((Md4c.UlDetail*)detail)->is_tight != 0);
                break;
            case OL:
                var list = (Md4c.OlDetail*)detail;
                push_list(true, list->start, list->is_tight != 0);
                break;
            case LI:
                var entry = (Md4c.LiDetail*)detail;
                TaskState task = NONE;
                if (entry->is_task != 0) {
                    task = entry->task_mark == ' ' ? TaskState.UNCHECKED : TaskState.CHECKED;
                }
                var index = ((ListItem)innermost()).children.length;
                push(new ListEntryItem() { index = index, task = task });
                break;
            case HR:
                push(new RuleItem());
                break;
            case H:
                push(new HeadingItem() { level = (int)((Md4c.HDetail*)detail)->level });
                break;
            case CODE:
                code.truncate();
                push(new CodeItem() { language = attribute(((Md4c.CodeDetail*)detail)->lang) });
                break;
            case P:
                push(new ParagraphItem());
                break;
            case TABLE:
                row = -1;
                push(new TableItem());
                break;
            case TR:
                row++;
                column = -1;
                break;
            case TH:
            case TD:
                column++;
                push(new TableCellItem() {
                    row = row,
                    column = column,
                    align = align_of(((Md4c.TdDetail*)detail)->align),
                });
                break;
            default:
                break;
        }
    }

    private static Glyph.Align align_of(Md4c.Align align) {
        switch (align) {
            case CENTER:
                return CENTER;
            case RIGHT:
                return END;
            default:
                return FILL;
        }
    }

    private void leave_block(Md4c.BlockType type) {
        switch (type) {
            case DOC:
            case THEAD:
            case TBODY:
            case TR:
                return;
            case LI:
                close_implicit_paragraph();
                break;
            case CODE:
                var content = code.str;
                if (content.has_suffix("\n")) content = content.substring(0, content.length - 1);
                ((CodeItem)innermost()).content = content;
                break;
            default:
                break;
        }
        pop();
    }

    private void enter_span(Md4c.SpanType type, void* detail) {
        switch (type) {
            case EM:
                italic++;
                break;
            case STRONG:
                bold++;
                break;
            case DEL:
                strikethrough++;
                break;
            case CODE:
                inline_code++;
                break;
            case A:
                link = attribute(((Md4c.ADetail*)detail)->href);
                break;
            case IMG:
                images.add(attribute(((Md4c.ImgDetail*)detail)->src) ?? "");
                image_has_text = false;
                break;
            default:
                break;
        }
    }

    private void leave_span(Md4c.SpanType type) {
        switch (type) {
            case EM:
                italic--;
                break;
            case STRONG:
                bold--;
                break;
            case DEL:
                strikethrough--;
                break;
            case CODE:
                inline_code--;
                break;
            case A:
                link = null;
                break;
            case IMG:
                if (!image_has_text) add_inline(images[images.length - 1]);
                images.remove_index(images.length - 1);
                break;
            default:
                break;
        }
    }

    private void add_text(Md4c.TextType type, string text) {
        if (innermost() is CodeItem) {
            code.append(text_of(type, text));
        } else {
            add_inline(text_of(type, text));
        }
    }

    private void add_inline(string content) {
        if (innermost() is ContainerItem) push(new ParagraphItem());
        image_has_text = true;

        InlineFlags flags = NONE;
        if (bold > 0) flags |= BOLD;
        if (italic > 0) flags |= ITALIC;
        if (strikethrough > 0) flags |= STRIKETHROUGH;
        if (inline_code > 0) flags |= CODE;
        if (images.length > 0) flags |= IMAGE;
        var source = images.length > 0 ? images[images.length - 1] : null;

        // md4c splits text, such as around entities
        var inlines = ((TextItem)innermost()).inlines;
        if (inlines.length > 0) {
            var last = inlines[inlines.length - 1];
            if (last.flags == flags && last.link == link && last.source == source) {
                last.content += content;
                return;
            }
        }
        inlines.add(new InlineItem() {
            content = content,
            flags = flags,
            link = link,
            source = source,
        });
    }
}
