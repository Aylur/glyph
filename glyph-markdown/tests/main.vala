string printed(Glyph.Widget widget, int columns = 40) {
    var terminal = new Glyph.HeadlessTerminal(columns, 10);
    terminal.color_profile = NO_COLOR;
    try {
        // styles are covered by the tests of spans
        return new Regex("\x1b\\[[0-9;:]*m|\x1b\\]8;[^\x1b]*\x1b\\\\").replace_literal(
            terminal.print(widget),
            -1,
            0,
            ""
        );
    } catch (RegexError error) {
        assert_no_error(error);
        assert_not_reached();
    }
}

void assert_shows(string content, string[] lines, int columns = 40) {
    var markdown = new GlyphMarkdown.Markdown(content);
    string[] actual = {};
    foreach (var line in printed(markdown, columns).split("\n")) actual += line.chomp();
    assert_cmpstr(string.joinv("\n", actual), EQ, string.joinv("\n", lines));
}

// what the inline factory gets, such as `a [bold]b`
string inlines(string content) {
    var result = new StringBuilder();
    var markdown = new GlyphMarkdown.Markdown(content);
    markdown.set_inline_factory((item) => {
        string[] names = {};
        if (BOLD in item.flags) names += "bold";
        if (ITALIC in item.flags) names += "italic";
        if (STRIKETHROUGH in item.flags) names += "strikethrough";
        if (CODE in item.flags) names += "code";
        if (IMAGE in item.flags) names += "image=" + item.source;
        if (item.link != null) names += "link=" + item.link;
        if (names.length > 0) result.append("[%s]".printf(string.joinv(" ", names)));
        result.append(item.content);
        result.append_c('|');
        return null;
    });
    return result.str;
}

void main(string[] args) {
    Test.init(ref args);

    Test.add_func("/inline/nesting", () => {
        assert_cmpstr(
            inlines("a **b *c*** ~~d~~"),
            EQ,
            "a |[bold]b |[bold italic]c| |[strikethrough]d|"
        );
        // closing the inner one must not end the outer one
        assert_cmpstr(inlines("**a __b__ c**"), EQ, "[bold]a b c|");
        assert_cmpstr(
            inlines("[**a** `b`](/u) c"),
            EQ,
            "[bold link=/u]a|[link=/u] |[code link=/u]b| c|"
        );
    });

    Test.add_func("/inline/images", () => {
        assert_cmpstr(inlines("![a](/i)"), EQ, "[image=/i]a|");
        assert_cmpstr(inlines("![](/i)"), EQ, "[image=/i]/i|");
        assert_cmpstr(inlines("[![a](/i) b](/u)"), EQ, "[image=/i link=/u]a|[link=/u] b|");
    });

    Test.add_func("/inline/text", () => {
        assert_cmpstr(inlines("a\nb  \nc"), EQ, "a b\nc|");
        assert_cmpstr(
            inlines("&lt;&eacute;&#65;&#x42;&#0;&#xD800;&nope; `&lt;`"),
            EQ,
            "<éAB\xef\xbf\xbd\xef\xbf\xbd&nope; |[code]&lt;|"
        );
        assert_cmpstr(inlines("[a](/?b&amp;c)"), EQ, "[link=/?b&c]a|");
        assert_cmpstr(inlines("<b>a</b>"), EQ, "<b>a</b>|");
        assert_cmpstr(inlines("www.a.com"), EQ, "[link=http://www.a.com]www.a.com|");
    });

    Test.add_func("/blocks/lists", () => {
        assert_shows("- a\n  - b\n    c\n- d", { "• a", "  ◦ b c", "• d" });
        assert_shows("- a\n\n  b\n- c", { "• a", "", "  b", "", "• c" });
        assert_shows("9. a\n10. b", { " 9. a", "10. b" });
        assert_shows("- [ ] a\n- [x] b\n- c", { "☐ a", "☑ b", "• c" });
        // text after a nested block starts another paragraph
        assert_shows("- a\n  > b\n\n  c", { "• a", "", "  │ b", "", "  c" });
        assert_shows("- one two three", { "• one two", "  three" }, 10);
    });

    Test.add_func("/blocks/other", () => {
        assert_shows("# a\nb\n\n---", { "a", "", "b", "", "─" });
        assert_shows("> a\n>\n> > b", { "│ a", "│", "│ │ b" });
        assert_shows("```\na\n\n b\n```", { "╭────╮", "│ a  │", "│    │", "│  b │", "╰────╯" });
        assert_shows("", { "" });
    });

    Test.add_func("/blocks/table", () => {
        assert_shows(
            "a|b|c\n-|-:|:-:\nlong|1|x\n2|long|long",
            {
                "╭──────┬──────┬──────╮",
                "│ a    │    b │  c   │",
                "├──────┼──────┼──────┤",
                "│ long │    1 │  x   │",
                "│ 2    │ long │ long │",
                "╰──────┴──────┴──────╯",
            }
        );
    });

    Test.add_func("/factories/blocks", () => {
        var markdown = new GlyphMarkdown.Markdown("# a\n\n> ```vala\n> b\n> ```\n\n---\n\nc");
        markdown.set_block_factory((item) => {
            if (item is GlyphMarkdown.RuleItem) return null;
            var code = item as GlyphMarkdown.CodeItem;
            if (code == null) return item.create_default();
            assert_true(code.language == "c" || code.parent is GlyphMarkdown.QuoteItem);
            var text = new Glyph.Text();
            text.append(new Glyph.Span("%s: %s".printf(code.language, code.content)));
            return text;
        });
        assert_cmpstr(printed(markdown), EQ, "a\n\n│ vala: b\n\nc");

        markdown.content = "```c\nd\n```";
        assert_cmpstr(printed(markdown), EQ, "c: d");
        markdown.set_block_factory(null);
        assert_cmpint(printed(markdown).index_of("╭"), EQ, 0);
    });

    Test.add_func("/factories/table", () => {
        var markdown = new GlyphMarkdown.Markdown("a|b\n-|-\nc|d");
        markdown.set_block_factory((item) => {
            var cell = item as GlyphMarkdown.TableCellItem;
            if (cell == null) return item.create_default();
            assert_true(cell.parent is GlyphMarkdown.TableItem);
            if (cell.content == "b") return null;
            var text = new Glyph.Text();
            text.append(new Glyph.Span("%s%d%d".printf(cell.content, cell.row, cell.column)));
            return text;
        });
        assert_cmpstr(
            printed(markdown),
            EQ,
            "╭───┬───╮\n│a00│   │\n├───┼───┤\n│c10│d11│\n╰───┴───╯"
        );

        markdown.set_block_factory((item) => {
            var grid = new Glyph.Grid();
            foreach (var cell in ((GlyphMarkdown.TableItem)item).get_cells())
                grid.attach(cell.create_text(), cell.row, cell.column);
            return grid;
        });
        assert_cmpstr(printed(markdown), EQ, "ac\nbd");
    });

    Test.add_func("/factories/styles", () => {
        var red = new Glyph.RgbColor(255, 0, 0);
        var markdown = new GlyphMarkdown.Markdown("# a *b* `c`");
        markdown.set_block_factory((item) => {
            return ((GlyphMarkdown.HeadingItem)item).create_text(new Glyph.Style(red, null, BOLD));
        });
        var spans = ((Glyph.Text)markdown.get_children().data).get_spans();
        assert_cmpint(spans.length, EQ, 4);
        // a style of its own must not lose that of the heading
        assert_true(spans[1].style.fg == red);
        assert_true(spans[1].style.attributes == (Glyph.Attributes.BOLD | Glyph.Attributes.ITALIC));
        assert_true(spans[3].style.fg != red);
    });

    Test.add_func("/items/outlive-widget", () => {
        GlyphMarkdown.CodeItem? code = null;
        var markdown = new GlyphMarkdown.Markdown("> ```\n> a\n> ```");
        markdown.set_block_factory((item) => {
            if (item is GlyphMarkdown.CodeItem) code = (GlyphMarkdown.CodeItem)item;
            return item.create_default();
        });
        markdown = null;
        assert_true(code.parent == null);
        assert_nonnull(code.create_default());
    });

    Test.run();
}
