[CCode (cheader_filename="md4c.h")]
namespace Md4c {
    [CCode (cname="MD_BLOCKTYPE", cprefix="MD_BLOCK_", has_type_id=false)]
    public enum BlockType {
        DOC,
        QUOTE,
        UL,
        OL,
        LI,
        HR,
        H,
        CODE,
        HTML,
        P,
        TABLE,
        THEAD,
        TBODY,
        TR,
        TH,
        TD,
    }

    [CCode (cname="MD_SPANTYPE", cprefix="MD_SPAN_", has_type_id=false)]
    public enum SpanType {
        EM,
        STRONG,
        A,
        IMG,
        CODE,
        DEL,
    }

    [CCode (cname="MD_TEXTTYPE", cprefix="MD_TEXT_", has_type_id=false)]
    public enum TextType {
        NORMAL,
        NULLCHAR,
        BR,
        SOFTBR,
        ENTITY,
        CODE,
        HTML,
    }

    [CCode (cname="MD_ALIGN", cprefix="MD_ALIGN_", has_type_id=false)]
    public enum Align {
        DEFAULT,
        LEFT,
        CENTER,
        RIGHT,
    }

    [CCode (cname="unsigned", cprefix="MD_FLAG_", has_type_id=false)]
    [Flags]
    public enum Flags {
        NOHTML,
        PERMISSIVEAUTOLINKS,
        STRIKETHROUGH,
        TABLES,
        TASKLISTS,
    }

    [CCode (cname="MD_ATTRIBUTE", has_type_id=false)]
    public struct Attribute {
        public char* text;
        public uint size;
        public TextType* substr_types;
        public uint* substr_offsets;
    }

    [CCode (cname="MD_BLOCK_UL_DETAIL", has_type_id=false)]
    public struct UlDetail {
        public int is_tight;
    }

    [CCode (cname="MD_BLOCK_OL_DETAIL", has_type_id=false)]
    public struct OlDetail {
        public uint start;
        public int is_tight;
    }

    [CCode (cname="MD_BLOCK_LI_DETAIL", has_type_id=false)]
    public struct LiDetail {
        public int is_task;
        public char task_mark;
    }

    [CCode (cname="MD_BLOCK_H_DETAIL", has_type_id=false)]
    public struct HDetail {
        public uint level;
    }

    [CCode (cname="MD_BLOCK_CODE_DETAIL", has_type_id=false)]
    public struct CodeDetail {
        public Attribute lang;
    }

    [CCode (cname="MD_BLOCK_TD_DETAIL", has_type_id=false)]
    public struct TdDetail {
        public Align align;
    }

    [CCode (cname="MD_SPAN_A_DETAIL", has_type_id=false)]
    public struct ADetail {
        public Attribute href;
    }

    [CCode (cname="MD_SPAN_IMG_DETAIL", has_type_id=false)]
    public struct ImgDetail {
        public Attribute src;
    }

    [CCode (has_target=false, has_typedef=false)]
    public delegate int BlockCallback(BlockType type, void* detail, void* data);

    [CCode (has_target=false, has_typedef=false)]
    public delegate int SpanCallback(SpanType type, void* detail, void* data);

    [CCode (has_target=false, has_typedef=false)]
    public delegate int TextCallback(
        TextType type,
        [CCode (type="const char*")] char* text,
        uint size,
        void* data
    );

    [CCode (cname="MD_PARSER", has_type_id=false)]
    public struct Parser {
        public Flags flags;
        public BlockCallback enter_block;
        public BlockCallback leave_block;
        public SpanCallback enter_span;
        public SpanCallback leave_span;
        public TextCallback text;
    }

    [CCode (cname="md_parse")]
    public int parse(char* text, uint size, Parser* parser, void* data);
}
