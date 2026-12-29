string describe_event(Object event) {
    if (event is Glyph.KeyEvent) {
        var key = (Glyph.KeyEvent)event;
        switch (key.action) {
            case Glyph.KeyAction.REPEAT:
                return key.to_string() + ":repeat";
            case Glyph.KeyAction.RELEASE:
                return key.to_string() + ":release";
            default:
                return key.to_string();
        }
    }
    if (event is Glyph.MouseEvent) {
        var mouse = (Glyph.MouseEvent)event;
        return "mouse:%s:%s:%d,%d".printf(
            ((EnumClass)typeof(Glyph.MouseButton).class_ref()).get_value(mouse.button).value_nick,
            ((EnumClass)typeof(Glyph.MouseAction).class_ref()).get_value(mouse.action).value_nick,
            mouse.x,
            mouse.y
        );
    }
    if (event is Glyph.InputParser.Paste) return "paste:" + ((Glyph.InputParser.Paste)event).text;
    if (event is Glyph.InputParser.Focus)
        return "focus:" + ((Glyph.InputParser.Focus)event).focused.to_string();
    if (event is Glyph.InputParser.Reply) {
        var reply = (Glyph.InputParser.Reply)event;
        switch (reply.kind) {
            case Glyph.InputParser.ReplyKind.DEVICE_ATTRIBUTES:
                return "reply:da";
            case Glyph.InputParser.ReplyKind.KITTY_KEYBOARD:
                return "reply:kitty:%d".printf(reply.value);
            case Glyph.InputParser.ReplyKind.MODE:
                return "reply:mode:%d:%d".printf(reply.mode, reply.value);
            case Glyph.InputParser.ReplyKind.VERSION:
                return "reply:version:" + reply.text;
            case Glyph.InputParser.ReplyKind.CURSOR_POSITION:
                return "reply:cursor:%d,%d".printf(reply.mode, reply.value);
            case Glyph.InputParser.ReplyKind.GRAPHICS:
                return "reply:graphics:" + reply.text;
            case Glyph.InputParser.ReplyKind.COLOR:
                if (reply.mode == 4) return "reply:palette:%d:%s".printf(reply.value, reply.text);
                return "reply:color:%d:%s".printf(reply.mode, reply.text);
        }
    }
    assert_not_reached();
}

string parse_all(Glyph.InputParser parser, GenericArray<Object> events) {
    string[] names = {};
    foreach (var event in events) names += describe_event(event);
    return string.joinv(" ", names);
}

void assert_parses(string input, string expected) {
    var parser = new Glyph.InputParser();
    var events = parser.feed(input.data);
    events.extend_and_steal(parser.flush());
    assert_cmpstr(parse_all(parser, events), CompareOperator.EQ, expected);
}

void add_input_tests() {
    Test.add_func("/input/characters", () => {
        assert_parses("ab日", "a b 日");
        assert_parses("\r\t\x7f", "enter tab backspace");
        assert_parses("\x03", "ctrl+c");
    });

    Test.add_func("/input/ctrl-space", () => {
        uint8[] nul = { 0 };
        var parser = new Glyph.InputParser();
        assert_cmpstr(parse_all(parser, parser.feed(nul)), CompareOperator.EQ, "ctrl+space");
    });

    Test.add_func("/input/split-utf8", () => {
        var parser = new Glyph.InputParser();
        var bytes = "日".data;
        assert_cmpuint(parser.feed(bytes[0:2]).length, CompareOperator.EQ, 0);
        assert_cmpstr(parse_all(parser, parser.feed(bytes[2:3])), CompareOperator.EQ, "日");
    });

    Test.add_func("/input/escape-timeout", () => {
        var parser = new Glyph.InputParser();
        assert_cmpuint(parser.feed("\x1b".data).length, CompareOperator.EQ, 0);
        assert_true(parser.needs_flush);
        assert_cmpstr(parse_all(parser, parser.flush()), CompareOperator.EQ, "escape");

        assert_cmpuint(parser.feed("\x1b[".data).length, CompareOperator.EQ, 0);
        assert_cmpstr(parse_all(parser, parser.flush()), CompareOperator.EQ, "alt+[");
    });

    Test.add_func("/input/alt", () => {
        assert_parses("\x1b" + "a", "alt+a");
        assert_parses("\x1b\x01", "ctrl+alt+a");
    });

    Test.add_func("/input/legacy-sequences", () => {
        assert_parses("\x1b[A\x1bOB\x1b[1;5C\x1b[Z", "up down ctrl+right shift+tab");
        assert_parses("\x1b[3~\x1b[5;3~\x1b[15~\x1bOP", "delete alt+page-up f5 f1");
        assert_parses("\x1b[27;5;9~", "ctrl+tab");
    });

    Test.add_func("/input/split-sequence", () => {
        var parser = new Glyph.InputParser();
        assert_cmpuint(parser.feed("\x1b[1;".data).length, CompareOperator.EQ, 0);
        assert_cmpstr(parse_all(parser, parser.feed("5C".data)), CompareOperator.EQ, "ctrl+right");
    });

    Test.add_func("/input/kitty", () => {
        assert_parses("\x1b[97;5u\x1b[27u", "ctrl+a escape");
        assert_parses("\x1b[97;1:2u\x1b[97;1:3u\x1b[1;1:3A", "a:repeat a:release up:release");
        assert_parses("\x1b[57404u\x1b[57428u", "5");
        assert_parses("\x1b[57361u\x1b[57362u\x1b[57363;5u", "print-screen pause ctrl+menu");

        var parser = new Glyph.InputParser();
        var key = (Glyph.KeyEvent)parser.feed("\x1b[97;2;65u".data)[0];
        assert_cmpstr(key.text, CompareOperator.EQ, "A");
    });

    Test.add_func("/input/mouse", () => {
        assert_parses("\x1b[<0;10;5M\x1b[<0;10;5m", "mouse:left:press:9,4 mouse:left:release:9,4");
        assert_parses(
            "\x1b[<35;1;1M\x1b[<65;3;3M",
            "mouse:none:motion:0,0 mouse:wheel-down:scroll:2,2"
        );
    });

    Test.add_func("/input/paste", () => {
        assert_parses("\x1b[200~hi\x1b[Athere\x1b[201~x", "paste:hi\x1b[Athere x");

        var parser = new Glyph.InputParser();
        parser.feed("\x1b[200~a".data);
        parser.feed("b\x1b[2".data);
        assert_false(parser.needs_flush);
        assert_cmpstr(parse_all(parser, parser.feed("01~".data)), CompareOperator.EQ, "paste:ab");
    });

    Test.add_func("/input/focus-and-replies", () => {
        assert_parses("\x1b[I\x1b[O", "focus:true focus:false");
        assert_parses("\x1b]11;rgb:0000/0000/0000\x1b\\x", "reply:color:11:rgb:0000/0000/0000 x");
        assert_parses(
            "\x1b]10;rgb:ff/80/00\x07\x1b]4;1;rgb:0/0/0\x07",
            "reply:color:10:rgb:ff/80/00 reply:palette:1:rgb:0/0/0"
        );
    });

    Test.add_func("/input/query-replies", () => {
        assert_parses(
            "\x1b[?1u\x1b[?2026;2$y\x1b[?2027;0$y",
            "reply:kitty:1 reply:mode:2026:2 reply:mode:2027:0"
        );
        assert_parses(
            "\x1bP>|kitty(0.35.2)\x1b\\\x1b[?62;22c",
            "reply:version:kitty(0.35.2) reply:da"
        );

        // cursor position reports are told apart from a modified F3 by their row
        assert_parses("\x1b[2;3R\x1b[1;5R\x1bOR", "reply:cursor:2,3 ctrl+f3 f3");
    });

    Test.add_func("/input/modifier-field", () => {
        // 0 is not a modifier field terminals send, and bits past the known ones are dropped
        assert_parses("\x1b[1;0A", "up");
        assert_parses("\x1b[1;261A", "ctrl+up");
    });
}
