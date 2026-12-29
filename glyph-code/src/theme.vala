/**
 * The styles of code by the names highlighting rules use, such as `keyword`,
 * `string` and `function.method`.
 */
public class GlyphCode.Theme : Object {
    private HashTable<string, Glyph.Style> styles = new HashTable<string, Glyph.Style>(
        str_hash,
        str_equal
    );

    /**
     * Emitted when a style is set.
     */
    public signal void changed();

    /**
     * A theme with the colors of the terminal.
     */
    public Theme.ansi() {
        color("attribute", YELLOW);
        color("boolean", CYAN);
        color("comment", BRIGHT_BLACK);
        color("conditional", MAGENTA);
        color("constant", CYAN);
        color("constructor", YELLOW);
        color("escape", CYAN);
        color("function", BLUE);
        color("keyword", MAGENTA);
        color("label", YELLOW);
        color("method", BLUE);
        color("module", YELLOW);
        color("namespace", YELLOW);
        color("number", CYAN);
        color("preproc", MAGENTA);
        color("punctuation.special", MAGENTA);
        color("repeat", MAGENTA);
        color("string", GREEN);
        color("string.special", CYAN);
        color("tag", RED);
        color("type", YELLOW);
        color("variable.builtin", RED);
        set_style("embedded", new Glyph.Style());
    }

    private void color(string name, Glyph.AnsiColor color) {
        set_style(name, new Glyph.Style(new Glyph.PaletteColor.ansi(color)));
    }

    /**
     * Sets the style for `name` and those below it, so `function` is used for
     * `function.method` unless that has its own. Without a style, code looks like
     * what it is part of.
     */
    public void set_style(string name, Glyph.Style? style) {
        if (style == null) {
            styles.remove(name);
        } else {
            styles[name] = style;
        }
        changed();
    }

    public Glyph.Style? get_style(string name) {
        var key = name;
        while (true) {
            var style = styles[key];
            if (style != null) return style;
            var dot = key.last_index_of_char('.');
            if (dot < 0) return null;
            key = key.substring(0, dot);
        }
    }
}
