/**
 * Turns raw terminal input into events. Bytes that could be the start of a
 * longer sequence are held back until more input arrives or [method@InputParser.flush]
 * gives up waiting, which is how a lone Escape is told apart from a sequence.
 */
internal class Glyph.InputParser {
    internal class Paste : Object {
        public string text;
    }

    internal class Focus : Object {
        public bool focused;
    }

    internal enum ReplyKind {
        DEVICE_ATTRIBUTES,
        KITTY_KEYBOARD,
        MODE,
        VERSION,
        CURSOR_POSITION,
        COLOR,
        GRAPHICS,
    }

    /**
     * The terminal's answer to a query, see [method@Terminal.enter].
     */
    internal class Reply : Object {
        public ReplyKind kind;
        public int mode;
        public int value;
        public string text;

        public Reply(ReplyKind kind) {
            this.kind = kind;
        }
    }

    private const string PASTE_END = "\x1b[201~";

    private ByteArray buffer = new ByteArray();

    // a cursor position report on the first row (CSI 1 ; column R) reads like a modified F3,
    // so it is only taken as a report while one is expected
    public bool expect_cursor_position = false;
    private ByteArray? paste;

    /**
     * Whether held back bytes should be flushed if no more input arrives.
     */
    public bool needs_flush {
        get { return buffer.len > 0 && paste == null; }
    }

    public GenericArray<Object> feed(uint8[] data) {
        buffer.append(data);
        return drain(false);
    }

    public GenericArray<Object> flush() {
        return drain(true);
    }

    public void reset() {
        buffer.set_size(0);
        paste = null;
    }

    private GenericArray<Object> drain(bool force) {
        var events = new GenericArray<Object>();
        uint pos = 0;
        while (pos < buffer.len) {
            var n = paste != null ? parse_paste(pos, events) : parse(pos, force, events);
            if (n == 0) break;
            pos += n;
        }
        buffer.remove_range(0, pos);
        return events;
    }

    private uint8 at(uint pos) {
        return buffer.data[pos];
    }

    private int parse_paste(uint pos, GenericArray<Object> events) {
        var data = buffer.data;
        for (var i = pos; i < buffer.len; i++) {
            if (data[i] != 0x1b) continue;

            if (matches_at(i, PASTE_END)) {
                paste.append(data[pos:i]);
                paste.append({ 0 });
                var text = ((string)paste.data).dup();
                paste = null;

                var event = new Paste();
                event.text = text.validate() ? text : text.make_valid();
                events.add(event);
                return (int)(i - pos + PASTE_END.length);
            }

            // the end marker may be split across reads
            if (is_prefix_at(i, PASTE_END)) {
                paste.append(data[pos:i]);
                return (int)(i - pos);
            }
        }

        paste.append(data[pos:buffer.len]);
        return (int)(buffer.len - pos);
    }

    private bool matches_at(uint pos, string seq) {
        if (buffer.len - pos < seq.length) return false;
        for (int i = 0; i < seq.length; i++) {
            if (at(pos + i) != seq[i]) return false;
        }
        return true;
    }

    private bool is_prefix_at(uint pos, string seq) {
        if (buffer.len - pos >= seq.length) return false;
        for (uint i = pos; i < buffer.len; i++) {
            if (at(i) != seq[(int)(i - pos)]) return false;
        }
        return true;
    }

    // Returns the number of bytes consumed, 0 when more input is needed.
    private int parse(uint pos, bool force, GenericArray<Object> events) {
        var c = at(pos);
        if (c == 0x1b) return parse_escape(pos, force, events);
        if (c < 0x20 || c == 0x7f) {
            events.add(control_key(c, Modifiers.NONE));
            return 1;
        }
        if (c < 0x80) {
            events.add(character(c, Modifiers.NONE));
            return 1;
        }
        return parse_utf8(pos, force, events);
    }

    private int parse_utf8(uint pos, bool force, GenericArray<Object> events) {
        var c = at(pos);
        int length;
        unichar cp;
        if (c >= 0xc2 && c <= 0xdf) {
            length = 2;
            cp = c & 0x1f;
        } else if (c >= 0xe0 && c <= 0xef) {
            length = 3;
            cp = c & 0x0f;
        } else if (c >= 0xf0 && c <= 0xf4) {
            length = 4;
            cp = c & 0x07;
        } else {
            return 1;
        }

        for (int i = 1; i < length; i++) {
            if (pos + i >= buffer.len) return force ? 1 : 0;
            var cont = at(pos + i);
            if ((cont & 0xc0) != 0x80) return 1;
            cp = (cp << 6) | (cont & 0x3f);
        }

        if (cp.validate()) events.add(character(cp, Modifiers.NONE));
        return length;
    }

    private int parse_escape(uint pos, bool force, GenericArray<Object> events) {
        if (pos + 1 >= buffer.len) {
            if (!force) return 0;
            events.add(named(Key.ESCAPE, Modifiers.NONE, KeyAction.PRESS));
            return 1;
        }

        var next = at(pos + 1);
        switch (next) {
            case '[':
                return parse_csi(pos, force, events);
            case 'O':
                return parse_ss3(pos, force, events);
            case ']':
            case 'P':
            case '_':
            case '^':
            case 'X':
                return skip_string(pos, force, events);
            case 0x1b:
                events.add(named(Key.ESCAPE, Modifiers.NONE, KeyAction.PRESS));
                return 1;
        }

        // ESC followed by a key is that key with Alt held
        var inner = new GenericArray<Object>();
        var n = parse(pos + 1, force, inner);
        if (n == 0) return 0;
        foreach (var event in inner) {
            var key = event as KeyEvent;
            events.add(key != null ? with_modifiers(key, Modifiers.ALT) : event);
        }
        return n + 1;
    }

    // Incomplete sequences that time out are taken as Alt plus the second byte.
    private int give_up(uint pos, GenericArray<Object> events) {
        events.add(character(at(pos + 1), Modifiers.ALT));
        return 2;
    }

    private int parse_ss3(uint pos, bool force, GenericArray<Object> events) {
        if (pos + 2 >= buffer.len) return force ? give_up(pos, events) : 0;

        Key key;
        switch (at(pos + 2)) {
            case 'A':
                key = Key.UP;
                break;
            case 'B':
                key = Key.DOWN;
                break;
            case 'C':
                key = Key.RIGHT;
                break;
            case 'D':
                key = Key.LEFT;
                break;
            case 'H':
                key = Key.HOME;
                break;
            case 'F':
                key = Key.END;
                break;
            case 'M':
                key = Key.ENTER;
                break;
            case 'P':
                key = Key.F1;
                break;
            case 'Q':
                key = Key.F2;
                break;
            case 'R':
                key = Key.F3;
                break;
            case 'S':
                key = Key.F4;
                break;
            default:
                return 3;
        }
        events.add(named(key, Modifiers.NONE, KeyAction.PRESS));
        return 3;
    }

    // OSC, DCS, APC, PM and SOS strings, of which only the XTVERSION, color
    // and kitty graphics replies are used
    private int skip_string(uint pos, bool force, GenericArray<Object> events) {
        for (var i = pos + 2; i < buffer.len; i++) {
            uint end;
            if (at(i) == 0x07) {
                end = i + 1;
            } else if (at(i) == 0x1b && i + 1 < buffer.len && at(i + 1) == '\\') {
                end = i + 2;
            } else {
                continue;
            }

            var sb = new StringBuilder();
            for (var j = pos + 2; j < i; j++) sb.append_c((char)at(j));
            var content = sb.str.make_valid();

            if (at(pos + 1) == 'P' && content.has_prefix(">|")) {
                var reply = new Reply(ReplyKind.VERSION);
                reply.text = content.substring(2);
                events.add(reply);
            } else if (
                at(pos + 1) == ']' && (content.has_prefix("10;") || content.has_prefix("11;"))
            ) {
                // OSC 10 and 11: the foreground and background color
                var reply = new Reply(ReplyKind.COLOR);
                reply.mode = int.parse(content);
                reply.text = content.substring(3);
                events.add(reply);
            } else if (at(pos + 1) == '_' && content.has_prefix("G")) {
                var reply = new Reply(ReplyKind.GRAPHICS);
                reply.text = content.substring(1);
                events.add(reply);
            } else if (at(pos + 1) == ']' && content.has_prefix("4;")) {
                // OSC 4: a palette color, `4;index;color`
                var fields = content.split(";", 3);
                if (fields.length == 3) {
                    var reply = new Reply(ReplyKind.COLOR);
                    reply.mode = 4;
                    reply.value = int.parse(fields[1]);
                    reply.text = fields[2];
                    events.add(reply);
                }
            }
            return (int)(end - pos);
        }
        return force ? give_up(pos, events) : 0;
    }

    private int parse_csi(uint pos, bool force, GenericArray<Object> events) {
        var i = pos + 2;
        while (i < buffer.len && at(i) >= 0x30 && at(i) <= 0x3f) i++;
        while (i < buffer.len && at(i) >= 0x20 && at(i) <= 0x2f) i++;

        if (i >= buffer.len) return force ? give_up(pos, events) : 0;

        var final = at(i);
        if (final < 0x40 || final > 0x7e) return give_up(pos, events);

        var sb = new StringBuilder();
        for (var j = pos + 2; j < i; j++) sb.append_c((char)at(j));
        var consumed = (int)(i - pos + 1);

        if (sb.str == "200" && final == '~') {
            paste = new ByteArray();
            return consumed;
        }

        handle_csi(sb.str, (char)final, events);
        return consumed;
    }

    private void handle_csi(string params, char final, GenericArray<Object> events) {
        if (params.has_prefix("<") && (final == 'M' || final == 'm')) {
            var mouse = sgr_mouse(params.substring(1), final == 'm');
            if (mouse != null) events.add(mouse);
            return;
        }

        if (params.has_prefix("?")) {
            var reply = query_reply(params.substring(1), final);
            if (reply != null) events.add(reply);
            return;
        }
        if (params.has_prefix(">") || params.has_prefix("=")) return;

        var fields = params.split(";");
        var number = field(fields, 0, 0, 1);
        var modifiers = modifiers_of(field(fields, 1, 0, 1));
        var action = key_action(field(fields, 1, 1, 1));

        Key? key = null;
        switch (final) {
            case 'A':
                key = Key.UP;
                break;
            case 'B':
                key = Key.DOWN;
                break;
            case 'C':
                key = Key.RIGHT;
                break;
            case 'D':
                key = Key.LEFT;
                break;
            case 'H':
                key = Key.HOME;
                break;
            case 'F':
                key = Key.END;
                break;
            case 'P':
                key = Key.F1;
                break;
            case 'Q':
                key = Key.F2;
                break;
            case 'R':
                if (fields.length == 2 && (number != 1 || expect_cursor_position)) {
                    var reply = new Reply(ReplyKind.CURSOR_POSITION);
                    reply.mode = number;
                    reply.value = field(fields, 1, 0, 1);
                    events.add(reply);
                    return;
                }
                key = Key.F3;
                break;
            case 'S':
                key = Key.F4;
                break;
            case 'Z':
                events.add(named(Key.TAB, modifiers | Modifiers.SHIFT, action));
                return;
            case 'I':
            case 'O':
                if (params == "") {
                    var focus = new Focus();
                    focus.focused = final == 'I';
                    events.add(focus);
                }
                return;
            case '~':
                if (number == 27) {
                    // xterm modifyOtherKeys: CSI 27 ; modifiers ; code ~
                    var code = field(fields, 2, 0, 0);
                    var event = from_code(code, modifiers, KeyAction.PRESS, null);
                    if (event != null) events.add(event);
                    return;
                }
                key = tilde_key(number);
                break;
            case 'u':
                var event = from_code(number, modifiers, action, field_text(fields, 2));
                if (event != null) events.add(event);
                return;
        }

        if (key != null) events.add(named(key, modifiers, action));
    }

    private static Reply? query_reply(string params, char final) {
        switch (final) {
            case 'c':
                return new Reply(ReplyKind.DEVICE_ATTRIBUTES);
            case 'u':
                var reply = new Reply(ReplyKind.KITTY_KEYBOARD);
                reply.value = int.parse(params);
                return reply;
            case 'y':
                // DECRQM: CSI ? mode ; value $ y
                if (!params.has_suffix("$"))
                    return null;
                var fields = params.substring(0, params.length - 1).split(";");
                if (fields.length != 2) return null;
                var reply = new Reply(ReplyKind.MODE);
                reply.mode = int.parse(fields[0]);
                reply.value = int.parse(fields[1]);
                return reply;
            default:
                return null;
        }
    }

    private static int field(string[] fields, int index, int sub, int fallback) {
        if (index >= fields.length) return fallback;
        var parts = fields[index].split(":");
        if (sub >= parts.length || parts[sub] == "") return fallback;
        return int.parse(parts[sub]);
    }

    private static string? field_text(string[] fields, int index) {
        if (index >= fields.length || fields[index] == "") return null;
        var sb = new StringBuilder();
        foreach (var part in fields[index].split(":")) {
            var cp = (unichar)int.parse(part);
            if (cp.validate()) sb.append_unichar(cp);
        }
        return sb.str;
    }

    // the modifier field is 1 plus the flags; terminals may send anything
    private static Modifiers modifiers_of(int value) {
        return (Modifiers)((int.max(1, value) - 1) & 0xff);
    }

    private static KeyAction key_action(int value) {
        switch (value) {
            case 2:
                return KeyAction.REPEAT;
            case 3:
                return KeyAction.RELEASE;
            default:
                return KeyAction.PRESS;
        }
    }

    private static Key? tilde_key(int number) {
        switch (number) {
            case 1:
            case 7:
                return Key.HOME;
            case 2:
                return Key.INSERT;
            case 3:
                return Key.DELETE;
            case 4:
            case 8:
                return Key.END;
            case 5:
                return Key.PAGE_UP;
            case 6:
                return Key.PAGE_DOWN;
            case 11:
                return Key.F1;
            case 12:
                return Key.F2;
            case 13:
                return Key.F3;
            case 14:
                return Key.F4;
            case 15:
                return Key.F5;
            case 17:
                return Key.F6;
            case 18:
                return Key.F7;
            case 19:
                return Key.F8;
            case 20:
                return Key.F9;
            case 21:
                return Key.F10;
            case 23:
                return Key.F11;
            case 24:
                return Key.F12;
            default:
                return null;
        }
    }

    // Key codes of the kitty keyboard protocol, see
    // https://sw.kovidgoyal.net/kitty/keyboard-protocol/#functional-key-definitions
    private static KeyEvent? from_code(
        int code,
        Modifiers modifiers,
        KeyAction action,
        string? text
    ) {
        switch (code) {
            case 27:
                return named(Key.ESCAPE, modifiers, action);
            case 13:
                return named(Key.ENTER, modifiers, action);
            case 9:
                return named(Key.TAB, modifiers, action);
            case 127:
                return named(Key.BACKSPACE, modifiers, action);
            case 57361:
                return named(Key.PRINT_SCREEN, modifiers, action);
            case 57362:
                return named(Key.PAUSE, modifiers, action);
            case 57363:
                return named(Key.MENU, modifiers, action);
            case 57414:
                return named(Key.ENTER, modifiers, action);
            case 57417:
                return named(Key.LEFT, modifiers, action);
            case 57418:
                return named(Key.RIGHT, modifiers, action);
            case 57419:
                return named(Key.UP, modifiers, action);
            case 57420:
                return named(Key.DOWN, modifiers, action);
            case 57421:
                return named(Key.PAGE_UP, modifiers, action);
            case 57422:
                return named(Key.PAGE_DOWN, modifiers, action);
            case 57423:
                return named(Key.HOME, modifiers, action);
            case 57424:
                return named(Key.END, modifiers, action);
            case 57425:
                return named(Key.INSERT, modifiers, action);
            case 57426:
                return named(Key.DELETE, modifiers, action);
        }

        unichar cp;
        if (code >= 57399 && code <= 57408) {
            cp = (unichar)('0' + code - 57399);
        } else {
            switch (code) {
                case 57409:
                    cp = '.';
                    break;
                case 57410:
                    cp = '/';
                    break;
                case 57411:
                    cp = '*';
                    break;
                case 57412:
                    cp = '-';
                    break;
                case 57413:
                    cp = '+';
                    break;
                case 57415:
                    cp = '=';
                    break;
                case 57416:
                    cp = ',';
                    break;
                default:
                    cp = (unichar)code;
                    break;
            }
        }

        // the rest of the private use area holds keys Glyph does not name, such as media keys
        if (cp >= 0xe000 && cp <= 0xf8ff)
            return null;
        if (!cp.validate() || cp < 0x20) return null;
        return character(cp, modifiers, action, text);
    }

    private MouseEvent? sgr_mouse(string params, bool release) {
        var fields = params.split(";");
        if (fields.length != 3) return null;

        var code = int.parse(fields[0]);
        var x = int.parse(fields[1]) - 1;
        var y = int.parse(fields[2]) - 1;

        var modifiers = Modifiers.NONE;
        if ((code & 4) != 0) modifiers |= Modifiers.SHIFT;
        if ((code & 8) != 0) modifiers |= Modifiers.ALT;
        if ((code & 16) != 0) modifiers |= Modifiers.CTRL;

        var motion = (code & 32) != 0;
        var low = code & 3;

        MouseButton button;
        if ((code & 64) != 0) {
            MouseButton[] wheel = {
                MouseButton.WHEEL_UP,
                MouseButton.WHEEL_DOWN,
                MouseButton.WHEEL_LEFT,
                MouseButton.WHEEL_RIGHT,
            };
            return new MouseEvent(wheel[low], MouseAction.SCROLL, x, y, modifiers);
        } else if ((code & 128) != 0) {
            button = low == 0 ? MouseButton.BACK : MouseButton.FORWARD;
        } else {
            MouseButton[] buttons = {
                MouseButton.LEFT,
                MouseButton.MIDDLE,
                MouseButton.RIGHT,
                MouseButton.NONE,
            };
            button = buttons[low];
        }

        MouseAction action;
        if (motion) {
            action = MouseAction.MOTION;
        } else if (release) {
            action = MouseAction.RELEASE;
        } else {
            action = MouseAction.PRESS;
        }
        return new MouseEvent(button, action, x, y, modifiers);
    }

    private static KeyEvent control_key(uint8 c, Modifiers modifiers) {
        switch (c) {
            case 0x09:
                return named(Key.TAB, modifiers, KeyAction.PRESS);
            case 0x0d:
                return named(Key.ENTER, modifiers, KeyAction.PRESS);
            case 0x7f:
                return named(Key.BACKSPACE, modifiers, KeyAction.PRESS);
            case 0x00:
                return character(' ', modifiers | Modifiers.CTRL);
        }
        if (c <= 0x1a) return character((unichar)('a' + c - 1), modifiers | Modifiers.CTRL);
        // 0x1c to 0x1f are ctrl+\\, ctrl+], ctrl+^ and ctrl+_
        return character((unichar)('\\' + c - 0x1c), modifiers | Modifiers.CTRL);
    }

    private static KeyEvent named(Key key, Modifiers modifiers, KeyAction action) {
        return new KeyEvent(key, 0, modifiers, action, "");
    }

    private static KeyEvent character(
        unichar cp,
        Modifiers modifiers,
        KeyAction action = KeyAction.PRESS,
        string? text = null
    ) {
        var inserts =
            (modifiers &
            (Modifiers.CTRL |
            Modifiers.ALT |
            Modifiers.SUPER |
            Modifiers.HYPER |
            Modifiers.META)) ==
            0;
        var fallback = inserts && action != KeyAction.RELEASE ? cp.to_string() : "";
        return new KeyEvent(Key.CHARACTER, cp, modifiers, action, text ?? fallback);
    }

    private static KeyEvent with_modifiers(KeyEvent event, Modifiers extra) {
        var modifiers = event.modifiers | extra;
        if (event.key == Key.CHARACTER) {
            return character((unichar)event.codepoint, modifiers, event.action);
        }
        return named(event.key, modifiers, event.action);
    }
}
