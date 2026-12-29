[CCode (cheader_filename="tree_sitter/api.h", cprefix="TS", lower_case_cprefix="ts_")]
namespace TreeSitter {
    [CCode (cname="TREE_SITTER_LANGUAGE_VERSION")]
    public const uint32 LANGUAGE_VERSION;
    [CCode (cname="TREE_SITTER_MIN_COMPATIBLE_LANGUAGE_VERSION")]
    public const uint32 MIN_COMPATIBLE_LANGUAGE_VERSION;

    [Compact]
    [CCode (cname="TSLanguage", free_function="")]
    public class Language {
        public uint32 abi_version();
    }

    [CCode (cname="TSNode", has_type_id=false, default_value="{0}")]
    [SimpleType]
    public struct Node {
        [CCode (cname="ts_node_start_byte")]
        public uint32 start_byte();
        [CCode (cname="ts_node_end_byte")]
        public uint32 end_byte();
    }

    [Compact]
    [CCode (cname="TSTree", free_function="ts_tree_delete")]
    public class Tree {
        public Node root_node();
    }

    [Compact]
    [CCode (cname="TSParser", free_function="ts_parser_delete")]
    public class Parser {
        [CCode (cname="ts_parser_new")]
        public Parser();
        public bool set_language(Language language);
        public Tree? parse_string(Tree? old_tree, string text, uint32 length);
    }

    [CCode (cname="TSQueryError", cprefix="TSQueryError", has_type_id=false)]
    public enum QueryError {
        [CCode (cname="TSQueryErrorNone")]
        NONE,
        [CCode (cname="TSQueryErrorSyntax")]
        SYNTAX,
        [CCode (cname="TSQueryErrorNodeType")]
        NODE_TYPE,
        [CCode (cname="TSQueryErrorField")]
        FIELD,
        [CCode (cname="TSQueryErrorCapture")]
        CAPTURE,
        [CCode (cname="TSQueryErrorStructure")]
        STRUCTURE,
        [CCode (cname="TSQueryErrorLanguage")]
        LANGUAGE,
    }

    [CCode (cname="TSQueryPredicateStepType", has_type_id=false)]
    public enum PredicateStepType {
        [CCode (cname="TSQueryPredicateStepTypeDone")]
        DONE,
        [CCode (cname="TSQueryPredicateStepTypeCapture")]
        CAPTURE,
        [CCode (cname="TSQueryPredicateStepTypeString")]
        STRING,
    }

    [CCode (
        cname="TSQueryPredicateStep",
        has_type_id=false,
        has_copy_function=false,
        has_destroy_function=false
    )]
    public struct PredicateStep {
        public PredicateStepType type;
        public uint32 value_id;
    }

    [CCode (
        cname="TSQueryCapture",
        has_type_id=false,
        has_copy_function=false,
        has_destroy_function=false
    )]
    public struct QueryCapture {
        public Node node;
        public uint32 index;
    }

    [CCode (
        cname="TSQueryMatch",
        has_type_id=false,
        has_copy_function=false,
        has_destroy_function=false
    )]
    public struct QueryMatch {
        public uint32 id;
        public uint16 pattern_index;
        [CCode (array_length_cname="capture_count", array_length_type="uint16_t")]
        public unowned QueryCapture[] captures;
    }

    [Compact]
    [CCode (cname="TSQuery", free_function="ts_query_delete")]
    public class Query {
        [CCode (cname="ts_query_new")]
        public Query(
            Language language,
            string source,
            uint32 length,
            out uint32 error_offset,
            out QueryError error_type
        );
        public uint32 pattern_count();
        public unowned string capture_name_for_id(uint32 index, out uint32 length);
        public unowned string string_value_for_id(uint32 index, out uint32 length);
        [CCode (array_length_pos=1.1, array_length_type="uint32_t")]
        public unowned PredicateStep[] predicates_for_pattern(uint32 index);
    }

    [Compact]
    [CCode (cname="TSQueryCursor", free_function="ts_query_cursor_delete")]
    public class QueryCursor {
        [CCode (cname="ts_query_cursor_new")]
        public QueryCursor();
        public void exec(Query query, Node node);
        public bool next_match(out QueryMatch match);
    }
}
