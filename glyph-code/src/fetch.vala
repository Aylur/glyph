/**
 * Builds grammars from their git repositories and keeps only the files needed to
 * load them.
 */
namespace GlyphCode.Fetch {
    private async string run(
        string[] argv,
        string? directory,
        Cancellable? cancellable
    ) throws Error {
        var launcher = new SubprocessLauncher(STDOUT_PIPE | STDERR_PIPE);
        if (directory != null) launcher.set_cwd(directory);
        // asking for credentials would draw over the app and wait for keys it reads
        launcher.setenv("GIT_TERMINAL_PROMPT", "0", true);
        launcher.setenv("GIT_ASKPASS", "true", true);
        launcher.setenv("SSH_ASKPASS_REQUIRE", "never", true);
        launcher.setenv("GIT_SSH_COMMAND", "ssh -oBatchMode=yes", false);
        // set when the app is started by git, such as from a hook
        launcher.unsetenv("GIT_DIR");
        launcher.unsetenv("GIT_WORK_TREE");
        launcher.unsetenv("GIT_INDEX_FILE");

        Subprocess process;
        try {
            process = launcher.spawnv(argv);
        } catch (Error error) {
            throw new CodeError.FETCH(
                "%s is needed to fetch a grammar: %s",
                argv[0],
                error.message
            );
        }

        string output, errors;
        try {
            yield process.communicate_utf8_async(null, cancellable, out output, out errors);
        } catch (Error error) {
            process.force_exit();
            throw error;
        }
        if (!process.get_successful())
            throw new CodeError.FETCH("%s failed: %s", argv[0], errors.strip());
        return output;
    }

    private void remove(File file) throws Error {
        if (file.query_file_type(NOFOLLOW_SYMLINKS) == DIRECTORY) {
            var children = file.enumerate_children(FileAttribute.STANDARD_NAME, NOFOLLOW_SYMLINKS);
            for (var info = children.next_file(); info != null; info = children.next_file())
                remove(file.get_child(info.get_name()));
        }
        file.delete();
    }

    // deleting a whole repository would block the app
    private async void remove_in_thread(File file) throws Error {
        var context = MainContext.ref_thread_default();
        SourceFunc resume = remove_in_thread.callback;
        Error? failure = null;
        new Thread<void>("glyph-code-remove", () => {
            try {
                remove(file);
            } catch (Error error) {
                failure = error;
            }
            var source = new IdleSource();
            source.set_priority(Priority.DEFAULT);
            source.set_callback((owned)resume);
            source.attach(context);
        });
        yield;
        if (failure != null) throw failure;
    }

    private bool is_file(string path) {
        return FileUtils.test(path, IS_REGULAR);
    }

    private async void build(
        string url,
        string? revision,
        string name,
        string source,
        string output,
        Cancellable? cancellable
    ) throws Error {
        yield run({ "git", "init", "--quiet", source }, null, cancellable);
        yield run(
            { "git", "fetch", "--quiet", "--depth=1", "--", url, revision ?? "HEAD" },
            source,
            cancellable
        );
        yield run({ "git", "checkout", "--quiet", "FETCH_HEAD" }, source, cancellable);

        // repositories with several grammars have a directory for each
        var root = Path.build_filename(source, name);
        if (!is_file(Path.build_filename(root, "src", "parser.c"))) root = source;
        var sources = Path.build_filename(root, "src");
        if (!is_file(Path.build_filename(sources, "parser.c")))
            throw new CodeError.GRAMMAR("%s has no src/parser.c for %s", url, name);
        if (is_file(Path.build_filename(sources, "scanner.cc")))
            throw new CodeError.GRAMMAR("the grammar for %s needs a C++ compiler", name);

        var highlights = Path.build_filename(root, "queries", "highlights.scm");
        if (!is_file(highlights))
            highlights = Path.build_filename(source, "queries", "highlights.scm");
        if (!is_file(highlights))
            throw new CodeError.HIGHLIGHTS("%s has no queries/highlights.scm for %s", url, name);

        string[] argv;
        Shell.parse_argv(Environment.get_variable("CC") ?? "cc", out argv);
        foreach (var argument in new string[] { "-shared", "-fPIC", "-O2", "-w", "-I", sources })
            argv += argument;
        argv += "-o";
        argv += Path.build_filename(output, "parser.so");
        argv += Path.build_filename(sources, "parser.c");
        var scanner = Path.build_filename(sources, "scanner.c");
        if (is_file(scanner)) argv += scanner;
        yield run(argv, null, cancellable);

        yield File.new_for_path(highlights).copy_async(
            File.new_for_path(Path.build_filename(output, "highlights.scm")),
            NONE,
            Priority.DEFAULT,
            cancellable,
            null
        );
    }

    /**
     * Returns the directory with the `parser.so` and `highlights.scm` of a grammar.
     */
    internal async string fetch(
        string url,
        string? revision,
        string name,
        Cancellable? cancellable
    ) throws Error {
        var cache = Path.build_filename(Environment.get_user_cache_dir(), "glyph-code");
        var key = Checksum.compute_for_string(SHA256, "%s\n%s".printf(url, revision ?? ""));
        var directory = Path.build_filename(cache, "%s-%s".printf(name, key.substring(0, 16)));
        if (FileUtils.test(directory, IS_DIR)) return directory;

        if (DirUtils.create_with_parents(cache, 0700) != 0)
            throw new CodeError.FETCH("cannot create %s: %s", cache, strerror(errno));
        // next to where it ends up, so that it can be moved there in one step
        var temporary = DirUtils.mkdtemp(Path.build_filename(cache, ".fetch-XXXXXX"));
        if (temporary == null)
            throw new CodeError.FETCH("cannot write to %s: %s", cache, strerror(errno));

        var output = Path.build_filename(temporary, "output");
        DirUtils.create(output, 0700);
        Error? failure = null;
        try {
            yield build(
                url,
                revision,
                name,
                Path.build_filename(temporary, "source"),
                output,
                cancellable
            );
            // it is there already when something else fetched it in the meantime
            if (FileUtils.rename(output, directory) != 0 && !FileUtils.test(directory, IS_DIR))
                throw new CodeError.FETCH("cannot create %s: %s", directory, strerror(errno));
        } catch (Error error) {
            failure = error;
        }

        try {
            yield remove_in_thread(File.new_for_path(temporary));
        } catch (Error error) {
            warning("Language.fetch: cannot remove %s: %s", temporary, error.message);
        }
        if (failure != null) throw failure;
        return directory;
    }
}
