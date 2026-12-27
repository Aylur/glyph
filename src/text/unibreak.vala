namespace Glyph.Unibreak {
    [CCode (cname="LINEBREAK_NOBREAK", cheader_filename="linebreak.h")]
    internal extern const char LINEBREAK_NOBREAK;

    [CCode (cname="set_linebreaks_utf8", cheader_filename="linebreak.h")]
    internal extern void set_linebreaks_utf8(
        [CCode (array_length=false)] uint8[] s,
        size_t len,
        string? lang,
        [CCode (array_length=false)] char[] brks
    );

    [CCode (cname="GRAPHEMEBREAK_BREAK", cheader_filename="graphemebreak.h")]
    internal extern const char GRAPHEMEBREAK_BREAK;

    [CCode (cname="set_graphemebreaks_utf8", cheader_filename="graphemebreak.h")]
    internal extern void set_graphemebreaks_utf8(
        [CCode (array_length=false)] uint8[] s,
        size_t len,
        string? lang,
        [CCode (array_length=false)] char[] brks
    );
}
