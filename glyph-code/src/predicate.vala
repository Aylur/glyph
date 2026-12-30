/**
 * A condition of a highlighting rule such as `(#match? @constant "^[A-Z]+$")`.
 * Tree-sitter parses these but does not evaluate them.
 */
internal class GlyphCode.Predicate {
    private enum Kind {
        EQUAL,
        MATCH,
        ANY_OF,
        NEVER,
    }

    private Kind kind;
    private bool negated = false;
    // whether one node of a capture is enough instead of all of them
    private bool any = false;
    private uint32 capture;
    // the capture to compare with, -1 for `values`
    private int64 other = -1;
    private string[] values = {};
    private Regex? regex;

    /**
     * Returns null for predicates that do not affect whether the rule applies.
     */
    public static Predicate? parse(
        TreeSitter.Query query,
        TreeSitter.PredicateStep[] steps
    ) throws CodeError {
        uint32 length;
        var name = query.string_value_for_id(steps[0].value_id, out length);
        // directives such as `#set!`
        if (name.has_suffix("!"))
            return null;
        // it takes more than the tree to tell which names are local, so none of them are
        if (name == "is-not?")
            return null;

        var predicate = new Predicate();
        if (name == "is?") {
            predicate.kind = NEVER;
            return predicate;
        }

        var operation = name;
        if (operation.has_prefix("any-") && operation != "any-of?") {
            predicate.any = true;
            operation = operation.substring(4);
        }
        if (operation.has_prefix("not-")) {
            predicate.negated = true;
            operation = operation.substring(4);
        }
        switch (operation) {
            case "eq?":
                predicate.kind = EQUAL;
                break;
            case "match?":
                predicate.kind = MATCH;
                break;
            case "any-of?":
                predicate.kind = ANY_OF;
                break;
            default:
                throw new CodeError.HIGHLIGHTS("unsupported condition #%s", name);
        }

        if (steps.length < 3 || steps[1].type != CAPTURE)
            throw new CodeError.HIGHLIGHTS("#%s needs a capture and a value", name);
        predicate.capture = steps[1].value_id;
        for (int i = 2; i < steps.length; i++) {
            if (steps[i].type == STRING) {
                predicate.values += query.string_value_for_id(steps[i].value_id, out length);
            } else if (predicate.kind == EQUAL) {
                predicate.other = steps[i].value_id;
            } else {
                throw new CodeError.HIGHLIGHTS("#%s compares with text only", name);
            }
        }

        if (predicate.kind == MATCH) {
            try {
                predicate.regex = new Regex(predicate.values[0]);
            } catch (RegexError error) {
                throw new CodeError.HIGHLIGHTS("#%s: %s", name, error.message);
            }
        }
        return predicate;
    }

    private static string[] texts_of(TreeSitter.QueryMatch match, int64 capture, string text) {
        string[] texts = {};
        foreach (var found in match.captures) {
            if (found.index != capture) continue;
            var start = found.node.start_byte();
            texts += text.substring(start, found.node.end_byte() - start);
        }
        return texts;
    }

    private bool test(string value, string[] expected) {
        if (kind == MATCH) return regex.match(value) != negated;
        return (value in expected) != negated;
    }

    public bool holds(TreeSitter.QueryMatch match, string text) {
        if (kind == NEVER) return false;

        var nodes = texts_of(match, capture, text);
        var expected = other >= 0 ? texts_of(match, other, text) : values;
        foreach (var node in nodes) {
            var passed = test(node, expected);
            if (passed == any) return passed;
        }
        // an optional capture that is not there has nothing to fail
        return !any || nodes.length == 0;
    }
}
