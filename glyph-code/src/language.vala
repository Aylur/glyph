public errordomain GlyphCode.CodeError {
    /**
     * The grammar failed to load:
     *
     *  - the file is missing or is not a shared library
     *  - it has no grammar for the language
     *  - it was made for an incompatible version of tree-sitter
     */
    GRAMMAR,
    /**
     * The highlighting rules are not valid for the grammar.
     */
    HIGHLIGHTS,
    /**
     * The grammar could not be downloaded or compiled.
     */
    FETCH,
}

/**
 * A tree-sitter grammar and its highlighting rules.
 */
public class GlyphCode.Language : Object {
    internal class Capture {
        public uint32 start;
        public uint32 end;
        public uint32 pattern;
        public string name;
    }

    private class Rule {
        public Predicate[] predicates = {};
    }

    private unowned TreeSitter.Language grammar;
    private TreeSitter.Query query;
    private Rule[] rules = {};

    public string name { get; construct; }

    /**
     * The highlighting rules, in the format of `highlights.scm`.
     */
    public string highlights { get; private set; default = ""; }

    /**
     * Downloads the grammar in the git repository at `url` and compiles it, which
     * requires git and a C compiler. The result is cached in `glyph-code` in the
     * user's cache directory.
     *
     * This runs code from the repository in the app, so only use repositories you
     * trust. Pass a commit hash as the `revision` to pin the code. Without a
     * revision the latest one is fetched, and later calls reuse it from the cache.
     *
     * `name` is the name of the language in the grammar, by default the part after
     * `tree-sitter-` in the `url`. It selects the grammar in repositories that have
     * several.
     *
     * Languages that extend another one, such as TypeScript extending JavaScript,
     * only have rules for what they add. Pass the other language as `base_language`
     * to include its rules.
     */
    public static async Language fetch(
        string url,
        string? revision = null,
        string? name = null,
        Language? base_language = null,
        Cancellable? cancellable = null
    ) throws Error {
        var language = name ?? name_from(url);
        // it becomes part of a path
        if (!Regex.match_simple("^[A-Za-z0-9_-]+$", language))
            throw new CodeError.GRAMMAR("\"%s\" is not the name of a language", language);

        var directory = yield Fetch.fetch(url, revision, language, cancellable);
        uint8[] contents;
        yield File.new_build_filename(directory, "highlights.scm").load_contents_async(
            cancellable,
            out contents,
            null
        );
        var highlights = (string)contents;
        if (base_language != null) highlights = base_language.highlights + "\n" + highlights;
        return new Language.load(language, Path.build_filename(directory, "parser.so"), highlights);
    }

    private static string name_from(string url) {
        var name = Path.get_basename(url);
        if (name.has_suffix(".git")) name = name.substring(0, name.length - 4);
        return name.has_prefix("tree-sitter-") ? name.substring(12) : name;
    }

    /**
     * Loads the grammar for `name` from the shared library at `path`. This runs
     * native code, so only load libraries you trust. The library stays loaded.
     *
     * `highlights` is the content of the `highlights.scm` that comes with the
     * grammar. When several rules match the same code the last one wins. For a
     * language that extends another one, such as TypeScript extending JavaScript,
     * join the rules of both with those of the extending language last.
     */
    public Language.load(string name, string path, string highlights) throws CodeError {
        Object(name: name);
        this.highlights = highlights;

        var module = Module.open(path, LAZY | LOCAL);
        if (module == null) throw new CodeError.GRAMMAR("%s", Module.error());

        void* symbol;
        var symbol_name = "tree_sitter_" + name.replace("-", "_");
        if (!module.symbol(symbol_name, out symbol) || symbol == null)
            throw new CodeError.GRAMMAR("%s has no grammar for %s", path, name);
        module.make_resident();
        grammar = ((GrammarFunc)symbol)();

        var version = grammar.abi_version();
        if (
            version < TreeSitter.MIN_COMPATIBLE_LANGUAGE_VERSION ||
            version > TreeSitter.LANGUAGE_VERSION
        ) {
            throw new CodeError.GRAMMAR(
                "the grammar for %s has version %u, and tree-sitter supports %u to %u",
                name,
                version,
                TreeSitter.MIN_COMPATIBLE_LANGUAGE_VERSION,
                TreeSitter.LANGUAGE_VERSION
            );
        }

        uint32 offset;
        TreeSitter.QueryError error;
        query = new TreeSitter.Query(grammar, highlights, highlights.length, out offset, out error);
        if (error != NONE) {
            var line = highlights.substring(0, offset).split("\n").length;
            throw new CodeError.HIGHLIGHTS(
                "line %d of the rules for %s: %s",
                line,
                name,
                describe(error)
            );
        }
        for (uint32 i = 0; i < query.pattern_count(); i++) rules += parse_rule(i);
    }

    [CCode (has_target=false)]
    private delegate unowned TreeSitter.Language GrammarFunc();

    private static string describe(TreeSitter.QueryError error) {
        switch (error) {
            case NODE_TYPE:
                return "the grammar has no such node";
            case FIELD:
                return "the grammar has no such field";
            case CAPTURE:
                return "unknown capture";
            case STRUCTURE:
                return "the grammar never has this structure";
            default:
                return "syntax error";
        }
    }

    private Rule parse_rule(uint32 pattern) throws CodeError {
        var rule = new Rule();
        unowned var steps = query.predicates_for_pattern(pattern);
        var start = 0;
        for (int i = 0; i < steps.length; i++) {
            if (steps[i].type != DONE) continue;
            var predicate = Predicate.parse(query, steps[start:i]);
            if (predicate != null) rule.predicates += predicate;
            start = i + 1;
        }
        return rule;
    }

    private static int compare(Capture a, Capture b) {
        if (a.start != b.start) return a.start < b.start ? -1 : 1;
        if (a.end != b.end) return a.end > b.end ? -1 : 1;
        return a.pattern < b.pattern ? -1 : (a.pattern > b.pattern ? 1 : 0);
    }

    /**
     * The highlighted ranges of `text` in bytes. A range comes before the ones that
     * override it.
     */
    internal GenericArray<Capture> highlight(string text) {
        var captures = new GenericArray<Capture>();
        var parser = new TreeSitter.Parser();
        parser.set_language(grammar);
        var tree = parser.parse_string(null, text, text.length);
        if (tree == null) return captures;

        var cursor = new TreeSitter.QueryCursor();
        cursor.exec(query, tree.root_node());
        TreeSitter.QueryMatch match;
        while (cursor.next_match(out match)) {
            if (!applies(rules[match.pattern_index], match, text)) continue;
            foreach (var found in match.captures) {
                uint32 length;
                var capture = new Capture();
                capture.name = query.capture_name_for_id(found.index, out length);
                capture.start = found.node.start_byte();
                capture.end = found.node.end_byte();
                capture.pattern = match.pattern_index;
                captures.add(capture);
            }
        }
        captures.sort(compare);
        return captures;
    }

    private static bool applies(Rule rule, TreeSitter.QueryMatch match, string text) {
        foreach (var predicate in rule.predicates) {
            if (!predicate.holds(match, text)) return false;
        }
        return true;
    }
}
