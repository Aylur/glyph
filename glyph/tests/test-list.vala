class Entity : Object {
    public string name { get; construct; }
    public int lines { get; construct; }

    public Entity(string name, int lines = 1) {
        Object(name: name, lines: lines);
    }
}

// Rows show the name of an item on each of its lines, after `>` with the cursor and `*` when
// selected. Counts the rows that exist and those that show an item.
class NameFactory : Glyph.ListItemFactory {
    public int existing = 0;
    public int bound = 0;

    construct {
        setup.connect((row) => {
            existing++;
            var span = new Glyph.Span();
            var text = new Glyph.Text();
            text.append(span);
            row.child = text;
            row.notify.connect(() => {
                var entity = row.item as Entity;
                if (entity == null) return;
                var line = "%s%s%s".printf(
                    row.focused ? ">" : "",
                    row.selected ? "*" : "",
                    entity.name
                );
                string[] lines = {};
                for (int i = 0; i < entity.lines; i++) lines += line;
                span.content = string.joinv("\n", lines);
            });
        });
        bind.connect(() => bound++);
        unbind.connect(() => bound--);
        teardown.connect(() => existing--);
    }
}

ListStore entities(int count, int lines = 1) {
    var store = new ListStore(typeof(Entity));
    for (int i = 0; i < count; i++) store.append(new Entity("%d".printf(i), lines));
    return store;
}

Glyph.ListView focused_list(
    Glyph.HeadlessTerminal terminal,
    out Glyph.Window window,
    Glyph.SelectionModel model,
    Glyph.ListItemFactory factory = new NameFactory()
) {
    var list = new Glyph.ListView(model, factory);
    window = present(terminal, list);
    assert_true(list.grab_focus());
    settle();
    return list;
}

void assert_rows(Glyph.HeadlessTerminal terminal, string expected) {
    settle();
    assert_cmpstr(terminal.get_text(), EQ, expected.replace(" ", "\n"));
}

string selection_of(Glyph.SelectionModel model) {
    string[] positions = {};
    foreach (var position in model.get_selection()) positions += position.to_string();
    return string.joinv(" ", positions);
}

// headers with the first letter of the item below
Glyph.ListItemFactory letter_headers() {
    var factory = new Glyph.ListItemFactory();
    factory.setup.connect((row) => row.child = new Glyph.Text());
    factory.bind.connect((row) => {
        var text = (Glyph.Text)row.child;
        foreach (var span in text.get_spans()) text.remove(span);
        text.append(new Glyph.Span("[%c]".printf(((Entity)row.item).name[0])));
    });
    return factory;
}

ListStore named(string names) {
    var store = new ListStore(typeof(Entity));
    foreach (var name in names.split(" ")) store.append(new Entity(name));
    return store;
}

string names_of(ListModel model) {
    string[] names = {};
    for (uint i = 0; i < model.get_n_items(); i++) names += ((Entity)model.get_item(i)).name;
    return string.joinv(" ", names);
}

Log changes_of(ListModel model) {
    var log = new Log();
    model.items_changed.connect((position, removed, added) => {
        log.add("%u-%u+%u".printf(position, removed, added));
    });
    return log;
}

string sections_of(Glyph.SectionModel model) {
    string[] sections = {};
    for (uint i = 0; i < model.get_n_items(); i++) {
        uint start, end;
        model.get_section(i, out start, out end);
        sections += "%s:%u-%u".printf(((Entity)model.get_item(i)).name, start, end);
    }
    return string.joinv(" ", sections);
}

void add_list_tests() {
    Test.add_func("/list/flatten", () => {
        var lists = new ListStore(typeof(ListModel));
        var a = named("a1 a2");
        lists.append(new ListStore(typeof(Entity)));
        lists.append(a);
        lists.append(new ListStore(typeof(Entity)));
        lists.append(named("c1"));
        // through a selection, which passes the sections on
        var model = new Glyph.MultiSelection(new Glyph.FlattenListModel(lists));
        assert_cmpstr(sections_of(model), EQ, "a1:0-2 a2:0-2 c1:2-3");

        string[] changes = {};
        model.items_changed.connect((position, removed, added) => {
            changes += "%u-%u+%u".printf(position, removed, added);
        });
        ((ListStore)lists.get_item(2)).append(new Entity("b1"));
        a.remove(0);
        lists.remove(1);
        // not part of it anymore
        a.append(new Entity("a3"));
        lists.insert(0, named("d1 d2"));
        assert_cmpstr(string.joinv(" ", changes), EQ, "2-0+1 0-1+0 0-1+0 0-0+2");
        assert_cmpstr(sections_of(model), EQ, "d1:0-2 d2:0-2 b1:2-3 c1:3-4");
    });

    Test.add_func("/list/filter", () => {
        var lists = new ListStore(typeof(ListModel));
        var a = named("a1 a2 a3");
        lists.append(a);
        lists.append(named("b2"));
        lists.append(named("c1 c3"));
        var filter = new Glyph.CustomFilter((item) => !((Entity)item).name.has_suffix("2"));
        var filtered = new Glyph.FilterListModel(new Glyph.FlattenListModel(lists), filter);
        var model = new Glyph.SingleSelection(filtered);
        assert_cmpstr(sections_of(model), EQ, "a1:0-2 a3:0-2 c1:2-4 c3:2-4");

        model.selected = 2;
        var changes = changes_of(model);
        a.remove(1);
        a.append(new Entity("a4"));
        assert_cmpstr(changes.to_string(), EQ, "2-0+1");
        assert_cmpuint(model.selected, EQ, 3);

        // the selected item is among those reported as changed and stays selected
        filter.set_filter_func((item) =>
            ((Entity)item).name != "a3" && ((Entity)item).name != "c3"
        );
        assert_cmpstr(changes.to_string(), EQ, "2-0+1, 1-4+3");
        assert_cmpstr(sections_of(model), EQ, "a1:0-2 a4:0-2 b2:2-3 c1:3-4");
        assert_cmpstr(((Entity)model.selected_item).name, EQ, "c1");
    });

    Test.add_func("/list/sort", () => {
        var store = named("b2 a1 c1 a2 b1");
        var by_number = new Glyph.CustomSorter((a, b) => {
            return strcmp(((Entity)a).name.substring(1), ((Entity)b).name.substring(1));
        });
        var by_letter = new Glyph.CustomSorter((a, b) => {
            return ((Entity)a).name[0] - ((Entity)b).name[0];
        });
        var model = new Glyph.SortListModel(store, by_number);
        // the same numbers are in the order of the store
        assert_cmpstr(names_of(model), EQ, "a1 c1 b1 b2 a2");

        var changes = changes_of(model);
        store.insert(0, new Entity("d1"));
        store.remove(3);
        assert_cmpstr(names_of(model), EQ, "d1 a1 b1 b2 a2");
        assert_cmpstr(changes.to_string(), EQ, "0-0+1, 2-1+0");

        model.section_sorter = by_letter;
        assert_cmpstr(sections_of(model), EQ, "a1:0-2 a2:0-2 b1:2-4 b2:2-4 d1:4-5");
        // the first and the only one of a section
        store.remove(2);
        store.remove(0);
        store.append(new Entity("c0"));
        assert_cmpstr(sections_of(model), EQ, "a2:0-1 b1:1-3 b2:1-3 c0:3-4");

        model.sorter = null;
        assert_cmpstr(names_of(model), EQ, "a2 b2 b1 c0");
    });

    // what is reported has to turn the old items into the new ones
    Test.add_func("/list/filter-sort-changes", () => {
        var random = new Rand.with_seed(7);
        var store = new ListStore(typeof(Entity));
        var filter = new Glyph.CustomFilter();
        var sorter = new Glyph.CustomSorter();
        var letters = new Glyph.CustomSorter((a, b) => {
            return ((Entity)a).name[0] - ((Entity)b).name[0];
        });
        var sorted = new Glyph.SortListModel(store, sorter);
        sorted.section_sorter = letters;
        var model = new Glyph.FilterListModel(sorted, filter);
        var mirror = new GenericArray<Object>();
        model.items_changed.connect((position, removed, added) => {
            if (removed > 0) mirror.remove_range(position, removed);
            for (uint i = position; i < position + added; i++)
                mirror.insert((int)i, model.get_item(i));
        });

        for (int step = 0; step < 400; step++) {
            var action = random.int_range(0, 8);
            if (action == 0) {
                var digit = random.int_range(0, 4);
                filter.set_filter_func((item) => ((Entity)item).name[1] - '0' != digit);
            } else if (action == 1) {
                var sign = random.boolean() ? 1 : -1;
                sorter.set_sort_func((a, b) => {
                    return sign * (((Entity)a).name[1] - ((Entity)b).name[1]);
                });
            } else {
                var n_items = (int)store.get_n_items();
                var position = random.int_range(0, n_items + 1);
                var removed = random.int_range(0, int.min(n_items - position, 4) + 1);
                Object[] added = {};
                for (int i = random.int_range(0, 5); i > 0; i--) {
                    var letter = 'a' + random.int_range(0, 4);
                    added += new Entity("%c%d".printf(letter, random.int_range(0, 4)));
                }
                store.splice(position, removed, added);
            }

            assert_cmpuint(model.get_n_items(), EQ, mirror.length);
            for (int i = 0; i < mirror.length; i++) {
                assert_true(model.get_item(i) == mirror[i]);
                if (i == 0) continue;
                var a = (Entity)mirror[i - 1];
                var b = (Entity)mirror[i];
                assert_true(
                    letters.compare(a, b) < 0 ||
                    (letters.compare(a, b) == 0 && sorter.compare(a, b) <= 0)
                );
                uint start, end;
                model.get_section(i, out start, out end);
                assert_true((start == i) == (a.name[0] != b.name[0]));
            }
        }
    });

    Test.add_func("/list/sort-in-view", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 6);
        Glyph.Window window;
        var sorted = new Glyph.SortListModel(named("b2 a1 b1 a2"));
        var list = focused_list(terminal, out window, new Glyph.SingleSelection(sorted));
        list.header_factory = letter_headers();
        settle();
        assert_rows(terminal, "[b] >*b2 a1 b1 a2 ");

        sorted.sorter = new Glyph.CustomSorter((a, b) => {
            return strcmp(((Entity)a).name, ((Entity)b).name);
        });
        settle();
        assert_rows(terminal, "[a] a1 a2 b1 >*b2 ");
        // the items stay where they are, only the sections change
        sorted.section_sorter = new Glyph.CustomSorter((a, b) => {
            return ((Entity)a).name[0] - ((Entity)b).name[0];
        });
        settle();
        assert_rows(terminal, "[a] a1 a2 [b] b1 >*b2");
    });

    Test.add_func("/list/headers", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 4);
        Glyph.Window window;
        var lists = new ListStore(typeof(ListModel));
        lists.append(named("a1 a2"));
        lists.append(named("b1"));
        lists.append(named("c1 c2 c3"));
        var selection = new Glyph.SingleSelection(new Glyph.FlattenListModel(lists));
        var list = focused_list(terminal, out window, selection);
        list.header_factory = letter_headers();
        assert_rows(terminal, "[a] >*a1 a2 [b]");
        assert_cmpint(list.max_scroll_y, EQ, 5);

        // the cursor skips them, and the first item of a section brings its header along
        terminal.send("\x1b[B\x1b[B");
        assert_rows(terminal, "a1 a2 [b] >*b1");
        terminal.send("\x1b[F");
        assert_rows(terminal, "[c] c1 c2 >*c3");
        terminal.send("\x1b[A\x1b[A");
        assert_rows(terminal, "[c] >*c1 c2 c3");
        terminal.send("\x1b[A");
        assert_rows(terminal, "[b] >*b1 [c] c1");

        // a header is not an item to click
        terminal.send(mouse(0, 0, 2) + mouse(0, 0, 2, true));
        assert_cmpint((int)selection.selected, EQ, 2);
        terminal.send(mouse(0, 0, 3) + mouse(0, 0, 3, true));
        assert_rows(terminal, "[b] b1 [c] >*c1");
        terminal.send("\x1b[H");
        assert_rows(terminal, "[a] >*a1 a2 [b]");

        list.header_factory = null;
        assert_rows(terminal, ">*a1 a2 b1 c1");
        window.close();
    });

    Test.add_func("/list/header-changes", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 4);
        Glyph.Window window;
        var lists = new ListStore(typeof(ListModel));
        var a = named("a1 a2");
        var b = named("b1 b2 b3");
        lists.append(a);
        lists.append(b);
        lists.append(named("c1"));
        var selection = new Glyph.NoSelection(new Glyph.FlattenListModel(lists));
        var list = focused_list(terminal, out window, selection);
        list.header_factory = letter_headers();
        // without the cursor
        window.focus_widget = null;
        list.scroll_y = 3;
        assert_rows(terminal, "[b] b1 b2 b3");

        // changes above leave the header where it is, also when a whole section goes
        a.append(new Entity("a3"));
        assert_rows(terminal, "[b] b1 b2 b3");
        assert_cmpint(list.scroll_y, EQ, 4);
        lists.remove(0);
        assert_rows(terminal, "[b] b1 b2 b3");
        list.scroll_y = 0;
        lists.insert(0, named("d1"));
        assert_rows(terminal, "[d] d1 [b] b1");

        list.scroll_y = 2;
        settle();
        // the header is about the item that is first now
        b.insert(0, new Entity("x1"));
        assert_rows(terminal, "[x] x1 b1 b2");
        b.remove(0);
        lists.remove(1);
        assert_rows(terminal, "[d] d1 [c] c1");
        window.close();
    });

    Test.add_func("/list/scroll", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 3);
        Glyph.Window window;
        var factory = new NameFactory();
        var selection = new Glyph.SingleSelection(entities(1000));
        var list = focused_list(terminal, out window, selection, factory);
        assert_rows(terminal, ">*0 1 2");
        assert_cmpint(list.max_scroll_y, EQ, 997);

        terminal.send("\x1b[B\x1b[B\x1b[B");
        assert_rows(terminal, "1 2 >*3");
        terminal.send("\x1b[F");
        assert_rows(terminal, "997 998 >*999");
        assert_cmpint(list.scroll_y, EQ, 997);
        terminal.send("\x1b[5~");
        assert_rows(terminal, ">*997 998 999");

        // the wheel leaves the cursor behind, and the keys go back to it
        terminal.send(mouse(64, 0, 0) + mouse(64, 0, 0));
        assert_rows(terminal, "991 992 993");
        terminal.send("\x1b[A");
        assert_rows(terminal, "994 995 >*996");
        list.scroll_y = 500;
        assert_rows(terminal, "500 501 502");

        assert_cmpint(factory.bound, EQ, 3);
        assert_cmpint(factory.existing, LE, 6);
        list.model = null;
        assert_cmpint(factory.bound, EQ, 0);
        assert_cmpint(factory.existing, EQ, 0);
        window.close();
    });

    Test.add_func("/list/row-heights", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 4);
        Glyph.Window window;
        var store = new ListStore(typeof(Entity));
        for (int i = 0; i < 30; i++) store.append(new Entity("%d".printf(i), i % 3 + 1));
        var list = focused_list(terminal, out window, new Glyph.SingleSelection(store));
        assert_rows(terminal, ">*0 1 1 2");

        terminal.send("\x1b[B\x1b[B");
        assert_rows(terminal, "1 >*2 >*2 >*2");

        // from the end up through rows that were never shown, cell by cell
        terminal.send("\x1b[F");
        assert_rows(terminal, "28 >*29 >*29 >*29");
        assert_cmpint(list.scroll_y, EQ, list.max_scroll_y);
        terminal.send(mouse(64, 0, 0));
        assert_rows(terminal, "26 27 28 28");
        for (int i = 0; i < 40; i++) {
            terminal.send(mouse(64, 0, 0));
            settle();
        }
        assert_rows(terminal, "0 1 1 2");
        assert_cmpint(list.scroll_y, EQ, 0);
        // all of them are known now
        assert_cmpint(list.max_scroll_y, EQ, 56);
        window.close();
    });

    Test.add_func("/list/natural-size", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 6);
        var box = new Glyph.Box(VERTICAL);
        var store = entities(1, 2);
        box.append(new Glyph.ListView(new Glyph.NoSelection(store), new NameFactory()));
        box.append(text_of("end"));
        var window = present(terminal, box);
        assert_rows(terminal, "0 0 end   ");

        // the height of a new row is only known once it is shown
        store.append(new Entity("b"));
        assert_rows(terminal, "0 0 b end  ");
        store.remove(0);
        assert_rows(terminal, "b end    ");
        window.close();
    });

    Test.add_func("/list/in-viewport", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 5);
        var factory = new NameFactory();
        var list = new Glyph.ListView(new Glyph.NoSelection(entities(100)), factory);
        list.max_content_height = 2;
        var viewport = new Glyph.Viewport();
        var box = new Glyph.Box(VERTICAL);
        box.append(list);
        box.append(text_of("end"));
        viewport.child = box;
        var window = present(terminal, viewport);

        assert_rows(terminal, "0 1 end  ");
        assert_cmpint(factory.bound, EQ, 2);
        window.close();
    });

    Test.add_func("/list/changes", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 3);
        Glyph.Window window;
        var store = entities(10);
        var selection = new Glyph.SingleSelection(store);
        focused_list(terminal, out window, selection);

        store.insert(0, new Entity("new"));
        assert_rows(terminal, "new >*0 1");

        // items added or removed before those on screen do not move them
        terminal.send(mouse(65, 0, 0));
        assert_rows(terminal, "2 3 4");
        store.insert(0, new Entity("newer"));
        assert_rows(terminal, "2 3 4");
        store.remove(0);
        store.remove(0);
        assert_rows(terminal, "2 3 4");

        // the cursor stays with the item when sorted, and goes to the next one when removed
        selection.selected = 3;
        store.sort((a, b) => strcmp(((Entity)b).name, ((Entity)a).name));
        assert_cmpint((int)selection.selected, EQ, 6);
        terminal.send("\x1b[A\x1b[B");
        assert_rows(terminal, "5 4 >*3");
        store.remove(6);
        assert_rows(terminal, "5 4 >*2");

        store.remove_all();
        assert_rows(terminal, "  ");
        assert_null(selection.selected_item);
        store.append(new Entity("last"));
        assert_rows(terminal, ">*last  ");
        window.close();
    });

    Test.add_func("/list/multi-selection", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 5);
        Glyph.Window window;
        var store = entities(5);
        var selection = new Glyph.MultiSelection(store);
        focused_list(terminal, out window, selection);
        assert_rows(terminal, ">0 1 2 3 4");

        terminal.send("\x1b[B\x1b[1;2B\x1b[1;2B");
        assert_cmpstr(selection_of(selection), EQ, "1 2 3");
        // back over where it started
        terminal.send("\x1b[1;2A\x1b[1;2A\x1b[1;2A");
        assert_rows(terminal, ">*0 *1 2 3 4");
        terminal.send("\x1b[1;5F ");
        assert_rows(terminal, "*0 *1 2 3 >*4");
        terminal.send(" ");
        assert_cmpstr(selection_of(selection), EQ, "0 1");

        // with ctrl and with shift
        terminal.send(mouse(16, 0, 3) + mouse(16, 0, 3, true));
        assert_cmpstr(selection_of(selection), EQ, "0 1 3");
        store.remove(0);
        store.sort((a, b) => strcmp(((Entity)b).name, ((Entity)a).name));
        assert_rows(terminal, "4 >*3 2 *1 ");
        terminal.send(mouse(4, 0, 2) + mouse(4, 0, 2, true));
        assert_rows(terminal, "4 *3 >*2 1 ");
        terminal.send("\x01");
        assert_cmpstr(selection_of(selection), EQ, "0 1 2 3");
        window.close();
    });

    Test.add_func("/list/letter-keys", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 4);
        Glyph.Window window;
        focused_list(terminal, out window, new Glyph.MultiSelection(entities(4)));

        terminal.send("jj");
        assert_rows(terminal, "0 1 >*2 3");
        terminal.send("k");
        assert_rows(terminal, "0 >*1 2 3");
        // shift as an uppercase letter and as a modifier
        terminal.send("J\x1b[106;2u");
        assert_rows(terminal, "0 *1 *2 >*3");
        terminal.send("K");
        assert_rows(terminal, "0 *1 >*2 3");
        // ctrl+k
        terminal.send("\x0b");
        assert_rows(terminal, "0 >*1 *2 3");
        window.close();
    });

    Test.add_func("/list/horizontal", () => {
        var terminal = new Glyph.HeadlessTerminal(12, 2);
        Glyph.Window window;
        var selection = new Glyph.MultiSelection(named("aa bbb cc dddd ee"));
        var list = focused_list(terminal, out window, selection);
        assert_rows(terminal, ">aa bbb");

        list.orientation = HORIZONTAL;
        settle();
        assert_cmpstr(terminal.get_text(), EQ, ">aabbbccdddd\n");
        assert_cmpint(list.max_scroll_x, GT, 0);
        assert_cmpint(list.max_scroll_y, EQ, 0);

        // only the keys along the orientation move the cursor
        terminal.send("lj\x1b[B\x1b[C");
        assert_cmpstr(selection_of(selection), EQ, "2");
        terminal.send("L\x1b[108;2u");
        assert_cmpstr(selection_of(selection), EQ, "2 3 4");
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "*cc*dddd>*ee\n");
        assert_cmpint(list.scroll_x, EQ, list.max_scroll_x);
        terminal.send("h\x1b[D");
        assert_cmpstr(selection_of(selection), EQ, "2");

        // the whole height of an item can be clicked
        terminal.send("\x1b[H");
        settle();
        terminal.send(mouse(0, 4, 1) + mouse(0, 4, 1, true));
        assert_cmpstr(selection_of(selection), EQ, "1");

        list.orientation = VERTICAL;
        assert_rows(terminal, "aa >*bbb");
        assert_cmpint(list.scroll_x, EQ, 0);
        window.close();
    });

    Test.add_func("/list/horizontal-scroll", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 1);
        Glyph.Window window;
        var factory = new NameFactory();
        var list = focused_list(terminal, out window, new Glyph.NoSelection(entities(10)), factory);
        list.orientation = HORIZONTAL;
        settle();

        terminal.send(mouse(67, 0, 0));
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "234567");
        assert_cmpint(factory.bound, EQ, 6);
        list.scroll_x = 100;
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "456789");
        list.scroll_to(3);
        settle();
        assert_cmpstr(terminal.get_text(), EQ, "345678");
        window.close();
    });

    Test.add_func("/list/horizontal-size", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 4);
        var store = entities(3, 2);
        var list = new Glyph.ListView(new Glyph.NoSelection(store), new NameFactory());
        list.orientation = HORIZONTAL;
        var row = new Glyph.Box();
        row.append(list);
        row.append(text_of("|"));
        var box = new Glyph.Box(VERTICAL);
        box.append(row);
        box.append(text_of("end"));
        var window = present(terminal, box);
        assert_rows(terminal, "012| 012 end ");

        list.max_content_width = 2;
        assert_rows(terminal, "01| 01 end ");
        window.close();
    });

    Test.add_func("/list/activate", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 3);
        Glyph.Window window;
        var selection = new Glyph.SingleSelection(entities(5));
        var list = focused_list(terminal, out window, selection);
        string[] activated = {};
        list.activate.connect((position) => activated += position.to_string());

        terminal.send("\x1b[B\r");
        string[] clicks = {};
        foreach (var y in new int[] { 0, 2, 2, 2 }) {
            terminal.send(mouse(0, 0, y) + mouse(0, 0, y, true));
            clicks += selection.selected.to_string();
        }
        assert_cmpstr(string.joinv(" ", clicks), EQ, "0 2 2 2");
        assert_cmpstr(string.joinv(" ", activated), EQ, "1 2");
        window.close();
    });

    Test.add_func("/list/focus-in-row", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 2);
        Glyph.Window window;
        var factory = new Glyph.ListItemFactory();
        Glyph.Input[] inputs = {};
        factory.setup.connect((row) => {
            var input = new Glyph.Input();
            row.child = input;
            inputs += input;
        });
        var selection = new Glyph.SingleSelection(entities(9));
        var list = focused_list(terminal, out window, selection, factory);

        terminal.send("\t");
        assert_true(inputs[0].has_focus || inputs[1].has_focus);
        terminal.send("\x1b[B");
        assert_cmpint((int)selection.selected, EQ, 0);
        // the widget shows another item after scrolling
        terminal.send(mouse(65, 0, 0));
        settle();
        assert_true(list.has_focus);
        window.close();
    });

    Test.add_func("/list/flatten-empty", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 2);
        Glyph.Window window;
        var lists = new ListStore(typeof(ListModel));
        var inner = new ListStore(typeof(Entity));
        lists.append(inner);
        var selection = new Glyph.SingleSelection(new Glyph.FlattenListModel(lists));
        var list = focused_list(terminal, out window, selection);
        list.header_factory = letter_headers();
        assert_rows(terminal, " ");

        inner.append(new Entity("a1"));
        assert_rows(terminal, "[a] >*a1");
        lists.remove_all();
        assert_rows(terminal, " ");
        window.close();
    });

    Test.add_func("/list/flatten-freed", () => {
        var lists = new ListStore(typeof(ListModel));
        var inner = named("a1");
        lists.append(inner);
        var model = new Glyph.FlattenListModel(lists);
        void* watched = model;
        model.add_weak_pointer(&watched);

        model = null;
        assert_null(watched);
        // the list does not report to a model that is gone
        inner.append(new Entity("a2"));
    });

    Test.add_func("/list/selection-falls-back", () => {
        var store = entities(3);
        var selection = new Glyph.SingleSelection(store);
        selection.selected = 2;
        var log = new Log();
        selection.selection_changed.connect((position, n_items) => {
            log.add("%u+%u".printf(position, n_items));
        });

        // an item that was neither added nor removed is selected
        store.remove(2);
        assert_cmpint((int)selection.selected, EQ, 1);
        assert_cmpstr(log.to_string(), EQ, "1+1");
        // the selected item only moves
        store.remove(0);
        assert_cmpint((int)selection.selected, EQ, 0);
        assert_cmpstr(log.to_string(), EQ, "1+1");
    });

    Test.add_func("/list/refill", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 3);
        Glyph.Window window;
        var store = entities(20);
        var list = focused_list(terminal, out window, new Glyph.SingleSelection(store));

        // revealing an item does not outlast the items
        list.scroll_to(0);
        store.remove_all();
        Object[] items = {};
        for (int i = 0; i < 20; i++) items += new Entity("%d".printf(i));
        store.splice(0, 0, items);
        assert_rows(terminal, ">*0 1 2");
        window.close();
    });

    Test.add_func("/list/rows-without-height", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 3);
        Glyph.Window window;
        var existing = 0;
        var factory = new Glyph.ListItemFactory();
        factory.setup.connect((row) => {
            existing++;
            var text = new Glyph.Text();
            text.visible = false;
            row.child = text;
        });
        focused_list(terminal, out window, new Glyph.NoSelection(entities(500)), factory);

        // only as many rows as there are on screen
        assert_cmpint(existing, EQ, 3);
        window.close();
    });
}
