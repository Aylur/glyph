[CCode (cprefix="", lower_case_cprefix="")]
namespace Unibreak {
    [CCode (cheader_filename="linebreak.h")]
    public const char LINEBREAK_NOBREAK;

    [CCode (cheader_filename="linebreak.h")]
    public void set_linebreaks_utf8(
        [CCode (array_length=false)] uint8[] s,
        size_t len,
        string? lang,
        [CCode (array_length=false)] char[] brks
    );

    [CCode (cheader_filename="graphemebreak.h")]
    public const char GRAPHEMEBREAK_BREAK;

    [CCode (cheader_filename="graphemebreak.h")]
    public void set_graphemebreaks_utf8(
        [CCode (array_length=false)] uint8[] s,
        size_t len,
        string? lang,
        [CCode (array_length=false)] char[] brks
    );
}
