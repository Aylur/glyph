const string[] NAMES = {
    "comment",
    "constant",
    "constructor",
    "embedded",
    "function",
    "function.builtin",
    "keyword",
    "number",
    "property",
    "string",
    "variable",
    "variable.builtin",
};

// what the grammar in `GLYPH_TEST_GRAMMARS` is highlighted as, such as `keyword(def) function(f)`
string highlighted(GlyphCode.Code code, GlyphCode.Theme theme) {
    var result = new StringBuilder();
    foreach (var span in code.text.get_spans()) {
        string? name = null;
        foreach (var candidate in NAMES) {
            if (span.style != null && theme.get_style(candidate) == span.style) name = candidate;
        }
        result.append(name == null ? span.content : "%s(%s)".printf(name, span.content));
    }
    return result.str;
}

GlyphCode.Theme named_theme() {
    var theme = new GlyphCode.Theme();
    foreach (var name in NAMES) theme.set_style(name, new Glyph.Style());
    return theme;
}

string grammar_path(string name) {
    return Path.build_filename(Environment.get_variable("GLYPH_TEST_GRAMMARS"), name, "parser");
}

GlyphCode.Language load(string name, string? highlights = null) {
    var rules = highlights;
    try {
        if (rules == null) {
            var directory = Environment.get_variable("GLYPH_TEST_GRAMMARS");
            FileUtils.get_contents(
                Path.build_filename(directory, name, "queries", "highlights.scm"),
                out rules
            );
        }
        return new GlyphCode.Language.load(name, grammar_path(name), rules);
    } catch (Error error) {
        Test.message("%s", error.message);
        assert_not_reached();
    }
}

void assert_highlights(string language, string? rules, string text, string expected) {
    assert_highlights_with(load(language, rules), text, expected);
}

void assert_highlights_with(GlyphCode.Language language, string text, string expected) {
    var theme = named_theme();
    var code = new GlyphCode.Code(text, language) { theme = theme };
    assert_cmpstr(highlighted(code, theme), EQ, expected);
}

string temporary_directory() {
    try {
        return DirUtils.make_tmp("glyph-code-XXXXXX");
    } catch (Error error) {
        assert_no_error(error);
        assert_not_reached();
    }
}

void run(string[] argv) {
    try {
        assert_true(new Subprocess.newv(argv, NONE).wait_check());
    } catch (Error error) {
        assert_no_error(error);
    }
}

void commit(string repository) {
    run({ "git", "init", "--quiet", repository });
    run({ "git", "-C", repository, "add", "--force", "." });
    run(
        {
            "git",
            "-C",
            repository,
            "-c",
            "user.name=test",
            "-c",
            "user.email=test",
            "-c",
            "commit.gpgsign=false",
            "commit",
            "--quiet",
            "--allow-empty",
            "-m",
            "test",
        }
    );
}

string[] cached() {
    string[] names = {};
    try {
        var path = Path.build_filename(Environment.get_user_cache_dir(), "glyph-code");
        var directory = Dir.open(path);
        for (var name = directory.read_name(); name != null; name = directory.read_name())
            names += name;
    } catch (Error error) {
        // there is no directory before the first fetch
    }
    return names;
}

GlyphCode.Language fetch(
    string url,
    Cancellable? cancellable = null,
    GlyphCode.Language? base_language = null
) throws Error {
    AsyncResult? result = null;
    GlyphCode.Language.fetch.begin(url, null, null, base_language, cancellable, (_, finished) =>
        result = finished
    );
    while (result == null) MainContext.default().iteration(true);
    return GlyphCode.Language.fetch.end(result);
}

void assert_fetch_fails(string url, Error expected, Cancellable? cancellable = null) {
    try {
        fetch(url, cancellable);
        assert_not_reached();
    } catch (Error error) {
        assert_error(error, expected.domain, expected.code);
    }
}

void assert_load_fails(string name, string path, string rules, string message) {
    try {
        new GlyphCode.Language.load(name, path, rules);
        assert_not_reached();
    } catch (GlyphCode.CodeError error) {
        if (!error.message.contains(message)) Test.message("%s", error.message);
        assert_true(error.message.contains(message));
    }
}

void main(string[] args) {
    // before anything asks for it, since it is only read once
    Environment.set_variable("XDG_CACHE_HOME", temporary_directory(), true);
    Test.init(ref args);

    Test.add_func("/theme/fallback", () => {
        var theme = new GlyphCode.Theme();
        var function = new Glyph.Style();
        theme.set_style("function", function);
        assert_true(theme.get_style("function.method.call") == function);
        assert_null(theme.get_style("functional"));
    });

    Test.add_func("/code/widget", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 4);
        var code = new GlyphCode.Code("one two") {
            wrap = true,
            padding = new Glyph.Edges(0, 0, 0, 1),
        };
        var window = new Glyph.Window.for_terminal(terminal) { child = code };
        try {
            window.present();
        } catch (Glyph.TerminalError error) {
            assert_no_error(error);
        }
        while (MainContext.default().iteration(false)) {}
        assert_cmpstr(terminal.get_text(), EQ, " one\n two\n\n");
        assert_true(window.pick(2, 0) == code);

        code.wrap = false;
        code.content = "a\nb\nc";
        while (MainContext.default().iteration(false)) {}
        assert_cmpstr(terminal.get_text(), EQ, " a\n b\n c\n");
    });

    if (Environment.get_variable("GLYPH_TEST_GRAMMARS") == null) {
        Test.add_func("/code", () => Test.skip("GLYPH_TEST_GRAMMARS is not set"));
        Test.run();
        return;
    }

    Test.add_func("/code/python", () => {
        assert_highlights(
            "python",
            null,
            "def f(é):\n    return len(f\"ü{é}\", MAX) # ö",
            "keyword(def) function(f)(variable(é)):\n    " +
            "keyword(return) function.builtin(len)(string(f\"ü)embedded({)variable(é)" +
            "embedded(})string(\"), constant(MAX)) comment(# ö)"
        );
    });

    Test.add_func("/code/javascript", () => {
        assert_highlights(
            "javascript",
            null,
            "const a = new Foo(1, console.b)",
            "keyword(const) variable(a) = keyword(new) constructor(Foo)" +
            "(number(1), variable.builtin(console).property(b))"
        );
    });

    Test.add_func("/code/conditions", () => {
        const string TEXT = "a = a\nb = c";
        string[,] cases = {
            { "((identifier) @keyword (#eq? @keyword \"a\"))", "keyword(a) = keyword(a)\nb = c" },
            {
                "((identifier) @keyword (#not-eq? @keyword \"a\"))",
                "a = a\nkeyword(b) = keyword(c)",
            },
            {
                "((identifier) @keyword (#any-of? @keyword \"b\" \"c\"))",
                "a = a\nkeyword(b) = keyword(c)",
            },
            {
                "((identifier) @keyword (#not-any-of? @keyword \"b\" \"c\"))",
                "keyword(a) = keyword(a)\nb = c",
            },
            { "((identifier) @keyword (#not-match? @keyword \"[ab]\"))", "a = a\nb = keyword(c)" },
            {
                "((assignment left: (_) @keyword right: (_) @string) (#eq? @keyword @string))",
                "keyword(a) = string(a)\nb = c",
            },
            // both have to hold
            {
                "((identifier) @keyword (#match? @keyword \"[ab]\") (#not-eq? @keyword \"a\"))",
                "a = a\nkeyword(b) = c",
            },
        };
        for (int i = 0; i < cases.length[0]; i++)
            assert_highlights("python", cases[i, 0], TEXT, cases[i, 1]);
    });

    Test.add_func("/code/quantified-conditions", () => {
        const string TEXT = "f(a, b)\nf(a, a)";
        const string RULE = "((argument_list ((identifier) @keyword \",\"?)+) (#%s @keyword \"a\"))";
        assert_highlights("python", RULE.printf("eq?"), TEXT, "f(a, b)\nf(keyword(a), keyword(a))");
        assert_highlights(
            "python",
            RULE.printf("any-eq?"),
            TEXT,
            "f(keyword(a), keyword(b))\nf(keyword(a), keyword(a))"
        );
    });

    Test.add_func("/code/errors", () => {
        var python = grammar_path("python");
        assert_load_fails("python", "/nonexistent", "", "/nonexistent");
        assert_load_fails("rust", python, "", "no grammar for rust");
        assert_load_fails("python", python, "(comment) @comment\n(nothing) @string", "line 2");
        assert_load_fails(
            "python",
            python,
            "((comment) @comment (#lua-match? @comment \"a\"))",
            "#lua-match?"
        );
        assert_load_fails(
            "python",
            python,
            "((comment) @comment (#match? @comment \"(\"))",
            "#match?"
        );
    });

    Test.add_func("/fetch/repository", () => {
        var directory = Environment.get_variable("GLYPH_TEST_GRAMMARS");
        var repository = Path.build_filename(temporary_directory(), "tree-sitter-python");
        run({ "cp", "-rL", Path.build_filename(directory, "python-source"), repository });
        run({ "chmod", "-R", "u+w", repository });
        commit(repository);
        var base_language = load("python", "\"=\" @keyword");

        for (int i = 0; i < 2; i++) {
            try {
                var python = fetch(repository, null, base_language);
                assert_highlights_with(python, "a = 1", "variable(a) keyword(=) number(1)");
            } catch (Error error) {
                assert_no_error(error);
            }
            // the second time it has to come from the cache
            run({ "rm", "-rf", repository });
        }
        assert_cmpint(cached().length, EQ, 1);
    });

    Test.add_func("/fetch/errors", () => {
        var before = cached().length;
        assert_fetch_fails("/nonexistent/tree-sitter-a", new GlyphCode.CodeError.FETCH(""));
        assert_fetch_fails("https://example.com/..", new GlyphCode.CodeError.GRAMMAR(""));

        var repository = Path.build_filename(temporary_directory(), "tree-sitter-empty");
        run({ "mkdir", repository });
        commit(repository);
        assert_fetch_fails(repository, new GlyphCode.CodeError.GRAMMAR(""));

        var cancellable = new Cancellable();
        cancellable.cancel();
        assert_fetch_fails(repository, new IOError.CANCELLED(""), cancellable);
        // nothing half finished is left behind
        assert_cmpint(cached().length, EQ, before);
    });

    Test.add_func("/code/changes", () => {
        var theme = named_theme();
        var code = new GlyphCode.Code(
            "None",
            load("python", "(comment) @comment")
        ) { theme = theme };
        code.content = "# a";
        assert_cmpstr(highlighted(code, theme), EQ, "comment(# a)");

        // the style of the text shows where that of the code has nothing
        var red = new Glyph.RgbColor(255, 0, 0);
        var blue = new Glyph.RgbColor(0, 0, 255);
        theme.set_style("comment", new Glyph.Style(red));
        code.style = new Glyph.Style(blue, blue);
        var style = code.text.get_spans()[0].style;
        assert_true(style.fg == red && style.bg == blue);

        code.language = null;
        assert_cmpint(code.text.get_spans().length, EQ, 1);
        assert_null(code.text.get_spans()[0].style);
    });

    Test.run();
}
