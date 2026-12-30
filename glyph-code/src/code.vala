/**
 * Shows source code with syntax highlighting.
 */
public class GlyphCode.Code : Glyph.Widget {
    private static Theme? default_theme;

    internal Glyph.Text text = new Glyph.Text();

    private Theme? _theme;
    private GenericArray<Language.Capture> captures = new GenericArray<Language.Capture>();
    private string? parsed_content;
    private Language? parsed_language;

    public string content { get; set; default = ""; }

    /**
     * The language of the code, null for no highlighting.
     */
    public Language? language { get; set; }

    /**
     * The styles of the code, null for [ctor@Theme.ansi]. Anything a style leaves
     * unset comes from [property@Code:style].
     */
    [CCode (notify=false)]
    public Theme? theme {
        get { return _theme; }
        set {
            if (_theme == value) return;
            if (_theme != null) _theme.changed.disconnect(restyle);
            _theme = value;
            if (_theme != null) _theme.changed.connect(restyle);
            restyle();
            notify_property("theme");
        }
    }

    /**
     * The style of code that has none in the theme.
     */
    public Glyph.Style? style { get; set; }

    /**
     * How lines are aligned, see [property@Glyph.Text:justify].
     */
    public Glyph.Justification justify { get; set; default = LEFT; }

    /**
     * Whether long lines wrap, see [property@Glyph.Text:wrap].
     */
    public bool wrap { get; set; }

    /**
     * Where to cut long lines, see [property@Glyph.Text:ellipsize].
     */
    public Glyph.EllipsizeMode ellipsize { get; set; default = NONE; }

    /**
     * The maximum number of lines to show, -1 for no limit.
     */
    public int lines { get; set; default = -1; }

    /**
     * The maximum natural width in cells, see [property@Glyph.Text:max-width-chars].
     */
    public int max_width_chars { get; set; default = -1; }

    public Code(string content = "", Language? language = null) {
        Object(content: content, language: language);
    }

    construct {
        text.parent = this;
        foreach (
            var name in new string[] {
                "style",
                "justify",
                "wrap",
                "ellipsize",
                "lines",
                "max-width-chars",
            }
        ) {
            bind_property(name, text, name);
        }
        notify["content"].connect(parse);
        notify["language"].connect(parse);
        notify["style"].connect(restyle);
    }

    private void parse() {
        // notified about each property set at construction once all of them are
        if (parsed_content == content && parsed_language == language)
            return;
        parsed_content = content;
        parsed_language = language;
        captures = language?.highlight(content) ?? new GenericArray<Language.Capture>();
        restyle();
    }

    private static Glyph.Style over(Glyph.Style style, Glyph.Style? below) {
        if (below == null) return style;
        return new Glyph.Style(
            style.fg ?? below.fg,
            style.bg ?? below.bg,
            style.attributes | below.attributes,
            style.underline != NONE ? style.underline : below.underline,
            style.underline_color ?? below.underline_color
        );
    }

    private void restyle() {
        var spans = text.get_spans();
        for (int i = spans.length - 1; i >= 0; i--) text.remove(spans[i]);
        if (parsed_content == null || parsed_content == "") return;

        if (_theme == null && default_theme == null) default_theme = new Theme.ansi();
        var theme = _theme ?? default_theme;

        // the style of each byte as an index into `styles`, where 0 is that of the text
        var painted = new int[parsed_content.length];
        var styles = new GenericArray<Glyph.Style?>();
        styles.add(null);
        var indices = new HashTable<string, int>(str_hash, str_equal);
        foreach (var capture in captures) {
            if (!(capture.name in indices)) {
                var style = theme.get_style(capture.name);
                indices[capture.name] = style == null ? -1 : styles.length;
                if (style != null) styles.add(over(style, this.style));
            }
            var index = indices[capture.name];
            if (index < 0) continue;
            for (uint i = capture.start; i < capture.end; i++) painted[i] = index;
        }

        var start = 0;
        for (int i = 1; i <= painted.length; i++) {
            if (i < painted.length && painted[i] == painted[start]) continue;
            text.append(new Glyph.Span(
                parsed_content.substring(start, i - start),
                styles[painted[start]]
            ));
            start = i;
        }
    }

    protected override void measure_content(
        Glyph.Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        text.measure(orientation, for_size, out minimum, out natural);
    }

    protected override void allocate_content(int width, int height) {
        text.allocate(0, 0, width, height);
    }

    protected override void draw_content(Glyph.Canvas canvas) {
        draw_child(text, canvas);
    }

    public override void dispose() {
        text.parent = null;
        base.dispose();
    }
}
