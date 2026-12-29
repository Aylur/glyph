// U+10EEEE, which stands for a cell of an image in the kitty graphics protocol
const string PLACEHOLDER = "\xf4\x8e\xbb\xae";

Glyph.Button button_with(string label) {
    var button = new Glyph.Button();
    button.child = text_of(label);
    button.halign = Glyph.Align.START;
    button.valign = Glyph.Align.START;
    return button;
}

Glyph.Slider slider_with(double[] values) {
    var slider = new Glyph.Slider();
    slider.max_value = 100;
    slider.step = 1;
    var track = new Glyph.Track();
    var fill = new Glyph.Fill();
    track.grapheme = "-";
    fill.grapheme = "=";
    track.insert_child(fill);
    foreach (var value in values) {
        var thumb = new Glyph.Thumb(value);
        thumb.grapheme = "o";
        track.insert_child(thumb);
    }
    slider.child = track;
    return slider;
}

void add_widget_tests() {
    Test.add_func("/box/insert", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 1);
        var box = new Glyph.Box();
        var a = text_of("a");
        var b = text_of("b");
        box.insert_child(b);
        box.insert_child(a, b);
        box.insert_child(text_of("c"));
        var window = present(terminal, box);
        assert_screen(terminal, "abc");

        // moves within the box, forwards, backwards and to the end
        box.insert_child(a, box.get_children().last().data);
        settle();
        assert_screen(terminal, "bac");
        box.insert_child(a, b);
        settle();
        assert_screen(terminal, "abc");
        box.insert_child(a);
        settle();
        assert_screen(terminal, "bca");
        window.close();
    });

    Test.add_func("/button/mouse", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var button = button_with("ok");
        var window = present(terminal, button);
        var clicks = 0;
        button.clicked.connect(() => clicks++);

        terminal.send(mouse(0, 1, 0));
        assert_true(button.pressed);
        assert_true(button.has_focus);
        assert_cmpint(clicks, CompareOperator.EQ, 0);
        terminal.send(mouse(0, 1, 0, true));
        assert_false(button.pressed);
        assert_cmpint(clicks, CompareOperator.EQ, 1);

        // released somewhere else
        terminal.send(mouse(0, 1, 0));
        terminal.send(mouse(0, 5, 1, true));
        assert_false(button.pressed);
        assert_cmpint(clicks, CompareOperator.EQ, 1);

        // the right button
        terminal.send(mouse(2, 1, 0));
        assert_false(button.pressed);
        terminal.send(mouse(2, 1, 0, true));
        assert_cmpint(clicks, CompareOperator.EQ, 1);
        window.close();
    });

    Test.add_func("/button/keys", () => {
        var terminal = new Glyph.HeadlessTerminal(10, 2);
        var button = button_with("ok");
        var input = new Glyph.Input();
        button.child = input;
        var window = present(terminal, button);
        var clicks = 0;
        button.clicked.connect(() => clicks++);

        button.grab_focus();
        terminal.send("\r");
        terminal.send(" ");
        assert_cmpint(clicks, CompareOperator.EQ, 2);
        // held down, with a modifier and another key
        terminal.send("\x1b[13;1:2u");
        terminal.send("\x1b[13;5u");
        terminal.send("x");
        assert_cmpint(clicks, CompareOperator.EQ, 2);

        input.grab_focus();
        terminal.send(" ");
        terminal.send("\r");
        assert_cmpint(clicks, CompareOperator.EQ, 2);
        assert_cmpstr(input.text, CompareOperator.EQ, " ");
        window.close();
    });

    Test.add_func("/meter/value", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 1);
        var meter = new Glyph.Meter(0.625);
        var track = new Glyph.Track();
        var fill = new Glyph.Fill();
        track.insert_child(fill);
        meter.child = track;
        var window = present(terminal, meter);
        assert_screen(terminal, "██▌");

        meter.value = 7;
        settle();
        assert_screen(terminal, "████");
        meter.value = -1;
        settle();
        assert_screen(terminal, "");
        meter.value = double.NAN;
        settle();
        assert_screen(terminal, "");

        // there are no blocks filled from the right
        meter.value = 0.6;
        meter.inverted = true;
        settle();
        assert_screen(terminal, "  ██");

        // other characters fill whole cells
        meter.inverted = false;
        meter.min_value = 10;
        meter.max_value = 20;
        meter.value = 16;
        fill.grapheme = "#";
        track.grapheme = "-";
        settle();
        assert_screen(terminal, "##--");
        window.close();
    });

    Test.add_func("/meter/pattern", () => {
        var terminal = new Glyph.HeadlessTerminal(5, 1);
        var meter = new Glyph.Meter(0.4);
        var track = new Glyph.Track();
        var fill = new Glyph.Fill();
        track.grapheme = "cd";
        fill.grapheme = "ab";
        track.insert_child(fill);
        meter.child = track;
        var window = present(terminal, meter);
        assert_screen(terminal, "abcdc");

        // characters stay where they are when the fill grows from the right
        meter.inverted = true;
        settle();
        assert_screen(terminal, "cdcba");
        meter.value = 0.6;
        settle();
        assert_screen(terminal, "cdaba");
        window.close();
    });

    Test.add_func("/separator/pattern", () => {
        var terminal = new Glyph.HeadlessTerminal(3, 3);
        var line = new Glyph.Separator(Glyph.Orientation.VERTICAL);
        line.grapheme = "|:";
        var window = present(terminal, line);
        // a single line even when it is given more room
        assert_screen(terminal, "|\n:\n|");
        window.close();
    });

    Test.add_func("/meter/style-cell", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 5);
        var red = new Glyph.PaletteColor(1);
        var green = new Glyph.PaletteColor(2);
        var blue = new Glyph.PaletteColor(4);
        var meter = new Glyph.Meter(0.625);
        var track = new Glyph.Track();
        var fill = new Glyph.Fill();
        meter.orientation = Glyph.Orientation.VERTICAL;
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        box.append(track);
        box.append(text_of("x"));
        meter.child = box;
        track.insert_child(fill);
        track.style = new Glyph.Style(null, blue);
        fill.style = new Glyph.Style(green, red);
        fill.style_cell.connect((cell, length) => {
            assert_cmpint(length, CompareOperator.EQ, 4);
            return cell == 0 ? new Glyph.Style(red) : null;
        });
        var window = present(terminal, meter);

        // counted from the bottom, with `style` where the handler returns null
        assert_screen(terminal, "\n▄\n█\n█\nx");
        assert_true(terminal.get_style(0, 3).fg.equal(red));
        assert_true(terminal.get_style(0, 2).fg.equal(green));
        // the partial block is drawn on the track
        assert_true(Glyph.Style.same(terminal.get_style(0, 1), new Glyph.Style(green, blue)));
        window.close();
    });

    Test.add_func("/meter/label", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 1);
        var green = new Glyph.PaletteColor(2);
        var meter = new Glyph.Meter(0.5);
        var track = new Glyph.Track();
        var fill = new Glyph.Fill();
        fill.style = new Glyph.Style(green);
        track.insert_child(fill);
        track.insert_child(text_of("abcd"));
        meter.child = track;
        var window = present(terminal, meter);

        // the filled part goes on behind text laid over it
        assert_screen(terminal, "abcd");
        assert_true(terminal.get_style(1, 0).bg.equal(green));
        assert_null(terminal.get_style(2, 0));
        window.close();
    });

    Test.add_func("/slider/keys", () => {
        var terminal = new Glyph.HeadlessTerminal(11, 1);
        var slider = slider_with({ 42 });
        slider.step = 5;
        var thumb = slider.get_thumbs()[0];
        var window = present(terminal, slider);
        var changes = 0, ends = 0;
        slider.change.connect(() => changes++);
        slider.change_end.connect(() => ends++);
        assert_screen(terminal, "====o------");

        // from the step it is shown at
        thumb.grab_focus();
        terminal.send("\x1b[C");
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 45);
        terminal.send("\x1b[B");
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 40);
        terminal.send("\x1b[5~");
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 50);
        terminal.send("\x1b[F");
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 100);
        settle();
        assert_screen(terminal, "==========o");
        assert_cmpint(changes, CompareOperator.EQ, 4);

        // already at the end
        terminal.send("\x1b[C");
        assert_cmpint(changes, CompareOperator.EQ, 4);
        assert_cmpint(ends, CompareOperator.EQ, 4);

        slider.inverted = true;
        terminal.send("\x1b[C");
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 95);
        window.close();
    });

    Test.add_func("/slider/drag", () => {
        var terminal = new Glyph.HeadlessTerminal(11, 3);
        var slider = slider_with({ 33 });
        slider.valign = Glyph.Align.START;
        var thumb = slider.get_thumbs()[0];
        var window = present(terminal, slider);
        var ends = 0;
        slider.change_end.connect(() => ends++);

        // holding it does not round the value to its cell
        terminal.send(mouse(0, 3, 0));
        assert_true(thumb.dragging && thumb.has_focus);
        terminal.send(mouse(32, 3, 1));
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 33);

        // off the track, and past its end
        terminal.send(mouse(32, 6, 2));
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 60);
        thumb.value = 0;
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 60);
        // another button does not end it
        terminal.send(mouse(2, 6, 2));
        terminal.send(mouse(2, 6, 2, true));
        terminal.send(mouse(32, 20, 2));
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 100);
        assert_cmpint(ends, CompareOperator.EQ, 0);
        terminal.send(mouse(0, 20, 2, true));
        assert_false(thumb.dragging);
        assert_cmpint(ends, CompareOperator.EQ, 1);
        terminal.send(mouse(35, 2, 0));
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 100);
        settle();

        // a press on the track moves it there
        terminal.send(mouse(0, 2, 0));
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 20);

        // closing while it is held
        window.close();
        assert_false(thumb.dragging);
    });

    Test.add_func("/slider/range", () => {
        var terminal = new Glyph.HeadlessTerminal(11, 1);
        var slider = slider_with({ 20, 60 });
        var thumbs = slider.get_thumbs();
        var window = present(terminal, slider);
        assert_screen(terminal, "--o===o----");

        // thumbs stop at each other
        terminal.send(mouse(0, 2, 0));
        terminal.send(mouse(32, 9, 0));
        terminal.send(mouse(0, 9, 0, true));
        assert_cmpfloat(thumbs[0].value, CompareOperator.EQ, 60);
        settle();
        assert_screen(terminal, "------o----");

        // of thumbs in the same cell the one that can move is dragged
        terminal.send(mouse(0, 6, 0));
        terminal.send(mouse(32, 4, 0));
        terminal.send(mouse(0, 4, 0, true));
        assert_cmpfloat(thumbs[0].value, CompareOperator.EQ, 40);
        assert_cmpfloat(thumbs[1].value, CompareOperator.EQ, 60);
        settle();

        // a press on the track moves the closest one
        terminal.send(mouse(0, 9, 0));
        terminal.send(mouse(0, 9, 0, true));
        assert_cmpfloat(thumbs[1].value, CompareOperator.EQ, 90);
        window.close();
    });

    Test.add_func("/slider/scrollbar", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 10);
        var slider = slider_with({ 0 });
        slider.orientation = Glyph.Orientation.VERTICAL;
        slider.inverted = true;
        slider.max_value = 24;
        slider.page_size = 8;
        var thumb = slider.get_thumbs()[0];
        var window = present(terminal, slider);
        // 8 of 32 rows
        assert_screen(terminal, "o\no\no\n-\n-\n-\n-\n-\n-\n-");

        terminal.send(mouse(65, 0, 5));
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 4);
        // held by its last cell
        settle();
        terminal.send(mouse(0, 0, 3));
        terminal.send(mouse(32, 0, 9));
        assert_cmpfloat(thumb.value, CompareOperator.EQ, 24);
        settle();
        assert_screen(terminal, "=\n=\n=\n=\n=\n=\n=\no\no\no");
        window.close();
    });

    Test.add_func("/image/half-blocks", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 2);
        var red = new Glyph.RgbColor(255, 0, 0);
        var blue = new Glyph.RgbColor(0, 0, 255);
        // 3x4 pixels with 2 pixels of padding after each row
        uint8[] pixels = {};
        string[] rows = { "rb.", "b..", "..r", "r.r" };
        foreach (var row in rows) {
            for (int i = 0; i < 3; i++) {
                uint8 alpha = row[i] == '.' ? 0 : 255;
                pixels += row[i] == 'r' ? 255 : 0;
                pixels += 0;
                pixels += row[i] == 'b' ? 255 : 0;
                pixels += alpha;
            }
            for (int i = 0; i < 8; i++) pixels += 9;
        }
        var image = new Glyph.Image(new Glyph.Texture(new Bytes(pixels), 3, 4, 20));
        // cells are twice as tall as wide, so 3x4 pixels are 3x2 cells when scaled up
        var window = present(terminal, image);

        assert_screen(terminal, " ▀▀\n ▄ ▀");
        assert_true(Glyph.Style.same(terminal.get_style(1, 0), new Glyph.Style(red, blue)));
        assert_true(Glyph.Style.same(terminal.get_style(2, 0), new Glyph.Style(blue)));
        assert_true(Glyph.Style.same(terminal.get_style(3, 1), new Glyph.Style(red, red)));
        window.close();
    });

    Test.add_func("/image/size", () => {
        var terminal = new Glyph.HeadlessTerminal(40, 40);
        // 200x100 pixels are 20x5 cells of 10x20 pixels
        var image = new Glyph.Image(new Glyph.Texture(new Bytes(new uint8[80000]), 200, 100));
        image.halign = Glyph.Align.START;
        var box = new Glyph.Box(Glyph.Orientation.VERTICAL);
        box.append(image);
        var window = present(terminal, box);
        assert_cmpint(image.width, CompareOperator.EQ, 20);
        assert_cmpint(image.height, CompareOperator.EQ, 5);

        // the height follows when there is less space
        terminal.resize(8, 40);
        settle();
        assert_cmpint(image.width, CompareOperator.EQ, 8);
        assert_cmpint(image.height, CompareOperator.EQ, 2);
        window.close();
    });

    Test.add_func("/image/kitty", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 4);
        var texture = new Glyph.Texture(new Bytes(new uint8[40 * 40 * 4]), 40, 40);
        var image = new Glyph.Image(texture);
        image.halign = Glyph.Align.START;
        image.valign = Glyph.Align.START;
        var window = present(terminal, image);
        terminal.take_output();

        terminal.send("\x1b_Gi=31,e=T,U=1;OK\x1b\\");
        settle();
        var output = terminal.take_output();
        // 6400 bytes go in 3 chunks
        assert_cmpint(output.split("m=1;").length - 1, CompareOperator.EQ, 2);
        assert_cmpint(output.split("m=0;").length - 1, CompareOperator.EQ, 1);
        assert_true(output.contains("a=t,f=32,q=2"));
        assert_true(output.contains("c=4,r=2\x1b\\"));
        // row 1, column 3
        assert_true(terminal.get_text().contains(PLACEHOLDER + "\u030d\u0310"));
        assert_cmpint(terminal.get_line(0).char_count(), CompareOperator.EQ, 4 * 3);

        // moving it draws other cells, but does not send the image again
        image.margin = new Glyph.Edges(1, 0, 0, 1);
        settle();
        output = terminal.take_output();
        assert_true(output.contains(PLACEHOLDER));
        assert_false(output.contains("\x1b_G"));

        // freed with the texture
        image.texture = null;
        texture = null;
        assert_true(terminal.take_output().contains("\x1b_Ga=d,d=I"));
        window.close();
    });

    Test.add_func("/image/kitty-leave", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 4);
        var image = new Glyph.Image(new Glyph.Texture(new Bytes(new uint8[16]), 2, 2));
        var window = present(terminal, image);
        terminal.send("\x1b_Gi=31,e=T,U=1;OK\x1b\\");
        settle();
        terminal.take_output();
        window.close();
        assert_true(terminal.take_output().contains("\x1b_Ga=d,d=I"));

        // sent again for the next window
        window.child = null;
        window = present(terminal, image);
        assert_true(terminal.take_output().contains("a=t,f=32"));
        window.close();

        // stays in the terminal with the output of an inline root
        window.child = null;
        var root = present_inline(terminal, image);
        assert_true(terminal.take_output().contains("a=t,f=32"));
        root.close();
        assert_false(terminal.take_output().contains("a=d"));
    });

    Test.add_func("/overlay/covers", () => {
        var terminal = new Glyph.HeadlessTerminal(8, 2);
        var blue = new Glyph.PaletteColor(4);
        var red = new Glyph.PaletteColor(1);
        var below = text_of("abcdef");
        below.style = new Glyph.Style(null, blue);
        var above = text_of("XY");
        above.style = new Glyph.Style(red);
        above.halign = Glyph.Align.END;
        var tall = text_of("1\n2\n3");
        tall.halign = Glyph.Align.START;

        var overlay = new Glyph.Overlay();
        overlay.halign = Glyph.Align.START;
        overlay.valign = Glyph.Align.START;
        overlay.append(below);
        overlay.append(above);
        overlay.append(tall);
        var window = present(terminal, overlay);

        // as large as the first child, which stays visible around the others
        assert_screen(terminal, "1bcdXY\n");
        assert_cmpint(overlay.height, CompareOperator.EQ, 1);

        // text without a background keeps the one it covers
        assert_true(Glyph.Style.same(terminal.get_style(4, 0), new Glyph.Style(red, blue)));

        assert_true(window.pick(5, 0) == above);
        assert_true(window.pick(2, 0) == below);
        window.close();
    });

    Test.add_func("/viewport/scroll", () => {
        var terminal = new Glyph.HeadlessTerminal(3, 3);
        var viewport = new Glyph.Viewport();
        viewport.child = column({ "1", "2", "3", "4", "5", "6", "7", "8" });
        viewport.focusable = true;
        var window = present(terminal, viewport);
        viewport.grab_focus();
        assert_screen(terminal, "1\n2\n3");
        assert_cmpint(viewport.max_scroll_y, CompareOperator.EQ, 5);

        terminal.send(mouse(65, 0, 0));
        settle();
        assert_screen(terminal, "4\n5\n6");
        assert_true(((Glyph.Text)window.pick(0, 0)).get_spans()[0].content == "4");

        // stops at the end, also when set past it
        terminal.send(mouse(65, 0, 0));
        settle();
        assert_screen(terminal, "6\n7\n8");
        terminal.send("\x1b[H");
        viewport.scroll_y = int.MAX;
        settle();
        assert_screen(terminal, "6\n7\n8");
        assert_cmpint(viewport.scroll_y, CompareOperator.EQ, 5);

        terminal.send("\x1b[5~");
        settle();
        assert_screen(terminal, "4\n5\n6");

        // printing shows all of it and leaves it where it was
        assert_cmpstr(terminal.print(viewport), CompareOperator.EQ, "1\n2\n3\n4\n5\n6\n7\n8");
        settle();
        assert_screen(terminal, "4\n5\n6");

        // content getting shorter scrolls back
        viewport.child = column({ "a", "b", "c", "d" });
        settle();
        assert_screen(terminal, "b\nc\nd");
        window.close();
    });

    Test.add_func("/viewport/horizontal", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 2);
        var viewport = new Glyph.Viewport();
        var text = wrapping_text("ab cd 日ef");
        viewport.child = text;
        var window = present(terminal, viewport);
        assert_screen(terminal, "ab\ncd");

        // no longer as narrow as the viewport, so the text does not wrap
        viewport.hscroll = true;
        settle();
        assert_screen(terminal, "ab c\n");

        // half of 日 is out of view, so none of it is drawn
        viewport.scroll_x = 7;
        settle();
        assert_cmpint(viewport.scroll_x, CompareOperator.EQ, 6);
        viewport.scroll_x = 3;
        settle();
        assert_screen(terminal, "cd\n");
        window.close();
    });

    Test.add_func("/viewport/scroll-to", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 3);
        var viewport = new Glyph.Viewport();
        viewport.border = new Glyph.Border.single(null, Glyph.Sides.TOP);
        var box = column({ "1", "2", "3" });
        var first = new Glyph.Input("first");
        var last = new Glyph.Input("last");
        box.prepend(first);
        box.append(last);
        viewport.child = box;
        var window = present(terminal, viewport);

        int x, y;
        first.grab_focus();
        settle();
        assert_true(terminal.get_cursor(out x, out y));
        assert_cmpint(y, CompareOperator.EQ, 1);

        // the cursor goes away with the input
        terminal.send(mouse(65, 0, 1));
        settle();
        assert_screen(terminal, "──────\n3\nlast");
        assert_false(terminal.get_cursor(out x, out y));

        terminal.send(mouse(64, 0, 1));
        last.grab_focus();
        viewport.scroll_to(last);
        settle();
        assert_screen(terminal, "──────\n3\nlast");
        assert_true(terminal.get_cursor(out x, out y));
        assert_cmpint(y, CompareOperator.EQ, 2);

        // before it was ever laid out
        var added = text_of("added");
        box.append(added);
        viewport.scroll_to(added);
        settle();
        assert_screen(terminal, "──────\nlast\nadded");
        window.close();
    });

    Test.add_func("/viewport/nested", () => {
        var terminal = new Glyph.HeadlessTerminal(3, 2);
        var inner = new Glyph.Viewport();
        inner.hscroll = true;
        inner.child = text_of("abcdef");
        var box = column({ "1", "2", "3" });
        box.prepend(inner);
        var outer = new Glyph.Viewport();
        outer.child = box;
        var window = present(terminal, outer);
        assert_screen(terminal, "abc\n1");

        terminal.send(mouse(67, 0, 0));
        settle();
        assert_screen(terminal, "def\n1");

        // the inner one has nothing to scroll this way, so the outer one does
        terminal.send(mouse(65, 0, 0));
        settle();
        assert_screen(terminal, "2\n3");
        window.close();
    });

    Test.add_func("/spinner/spins", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 1);
        var spinner = new Glyph.Spinner({ "a", "bb" });
        spinner.interval = 20;
        var box = new Glyph.Box(Glyph.Orientation.HORIZONTAL);
        box.append(spinner);
        box.append(text_of("|"));
        var window = present(terminal, box);

        var seen = new GenericSet<string>(str_hash, str_equal);
        for (int i = 0; i < 20; i++) {
            run_for(10);
            seen.add(terminal.get_text());
        }
        // the text after it does not move
        assert_cmpuint(seen.length, CompareOperator.EQ, 2);
        assert_true(seen.contains("a |"));
        assert_true(seen.contains("bb|"));
        window.close();
    });

    Test.add_func("/spinner/frame-style", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 1);
        var spinner = new Glyph.Spinner({ "0", "1", "2" });
        spinner.interval = 10;
        var styles = new Glyph.Style[3];
        for (int i = 0; i < 3; i++) styles[i] = new Glyph.Style(new Glyph.PaletteColor((uint8)i));
        var steps = 0;
        spinner.frame.connect((step) => {
            steps++;
            spinner.style = styles[step % 3];
        });
        var window = present(terminal, spinner);
        while (steps == 0) MainContext.default().iteration(true);
        settle();

        // the style set for a frame is drawn together with its text
        for (int i = 0; i < 40; i++) {
            run_for(3);
            var shown = int.parse(terminal.get_text());
            assert_true(Glyph.Style.same(terminal.get_style(0, 0), styles[shown]));
        }
        assert_cmpint(steps, CompareOperator.GT, 3);
        window.close();
    });

    Test.add_func("/spinner/interval-change", () => {
        var terminal = new Glyph.HeadlessTerminal(1, 1);
        var spinner = new Glyph.Spinner.dots();
        spinner.interval = 10;
        uint[] steps = {};
        spinner.frame.connect((step) => {
            steps += step;
            spinner.interval = steps.length % 2 == 0 ? 10 : 15;
        });
        var window = present(terminal, spinner);
        run_for(150);

        // continues from the step it was at, give or take steps missed under load
        assert_cmpint(steps.length, CompareOperator.GT, 3);
        for (int i = 1; i < steps.length; i++) {
            assert_true(steps[i] > steps[i - 1] && steps[i] - steps[i - 1] < 20);
        }
        window.close();
    });

    Test.add_func("/spinner/stops-when-hidden", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 1);
        var spinner = new Glyph.Spinner.dots();
        spinner.interval = 10;
        var window = present(terminal, spinner);
        run_for(50);

        spinner.visible = false;
        run_for(50);
        var frame_time = terminal.frame_clock.frame_time;
        run_for(100);
        assert_true(terminal.frame_clock.frame_time == frame_time);

        spinner.visible = true;
        run_for(50);
        assert_true(terminal.frame_clock.frame_time > frame_time);
        window.close();
    });

    Test.add_func("/meter/fill-outside-track", () => {
        var terminal = new Glyph.HeadlessTerminal(4, 1);
        var meter = new Glyph.Meter(0.5);
        var track = new Glyph.Track();
        var fill = new Glyph.Fill();
        fill.grapheme = "ab";
        track.insert_child(fill);
        meter.child = track;
        meter.inverted = true;
        var box = new Glyph.Box();
        box.append(meter);
        var window = present(terminal, box);

        // drawn longer than the track that placed it last
        fill.hexpand = true;
        box.remove(meter);
        box.append(fill);
        terminal.resize(8, 1);
        settle();
        assert_cmpint(terminal.get_text().char_count(), CompareOperator.EQ, 8);
        window.close();
    });

    Test.add_func("/image/kitty-no-color", () => {
        var terminal = new Glyph.HeadlessTerminal(6, 4);
        terminal.color_profile = Glyph.ColorProfile.NO_COLOR;
        var image = new Glyph.Image(new Glyph.Texture(new Bytes(new uint8[16]), 2, 2));
        var window = present(terminal, image);
        terminal.take_output();
        terminal.send("\x1b_Gi=31,e=T,U=1;OK\x1b\\");
        settle();

        // the image and its placement are not colors
        var output = terminal.take_output();
        assert_true(output.contains(";38;2;"));
        assert_true(output.contains(";58;2;"));
        window.close();
    });
}
