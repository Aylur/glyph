/**
 * A terminal without a TTY for tests. Output is interpreted into an in-memory
 * screen that can be inspected, and input is fed in with [method@HeadlessTerminal.send].
 *
 * Frames are drawn from an idle callback, so iterate the main context after
 * changing widgets before inspecting the screen.
 */
public class Glyph.HeadlessTerminal : Terminal {
    private HeadlessDevice device;

    public HeadlessTerminal(int columns = 80, int rows = 24) {
        Object();
        resize(columns, rows);
    }

    construct {
        // independent of the environment the tests run in
        color_profile = ColorProfile.TRUE_COLOR;
        device = new HeadlessDevice(this);
        set_device(device);
        device.resize(columns, rows);
    }

    /**
     * Changes the size as if the terminal window was resized. The screen is cleared.
     */
    public void resize(int columns, int rows) {
        device.resize(columns, rows);
        set_size(columns, rows);
    }

    /**
     * Feeds `input` as if it was typed. Escape sequences are expected to be
     * complete, so a lone ESC is the Escape key right away.
     */
    public void send(string input) {
        receive(input.data, true);
    }

    /**
     * The screen as text, one line per row with trailing spaces removed.
     */
    public string get_text() {
        var sb = new StringBuilder();
        for (int y = 0; y < device.screen.height; y++) {
            if (y > 0) sb.append_c('\n');
            sb.append(get_line(y));
        }
        return sb.str;
    }

    /**
     * Row `y` of the screen as text with trailing spaces removed.
     */
    internal string get_line(int y) {
        var screen = device.screen;
        if (y < 0 || y >= screen.height) return "";

        var sb = new StringBuilder();
        for (int x = 0; x < screen.width; x++) {
            unowned var grapheme = screen.cells[y * screen.width + x].grapheme;
            if (grapheme != null) sb.append(grapheme);
        }
        return sb.str.chomp();
    }

    /**
     * The URL of the hyperlink (OSC 8) the cell at `x`, `y` is part of, null for none.
     */
    public string? get_link(int x, int y) {
        var screen = device.screen;
        if (x < 0 || y < 0 || x >= screen.width || y >= screen.height) return null;
        return screen.cells[y * screen.width + x].link;
    }

    /**
     * The style of the cell at `x`, `y`, null for the terminal's default style.
     */
    public Style? get_style(int x, int y) {
        var screen = device.screen;
        if (x < 0 || y < 0 || x >= screen.width || y >= screen.height) return null;
        return screen.cells[y * screen.width + x].style;
    }

    /**
     * Makes the emulated terminal segment grapheme clusters without mode 2027,
     * like some terminals do.
     */
    public void cluster_graphemes() {
        device.graphemes = true;
    }

    /**
     * Lines scrolled off the top of the screen, oldest first, with trailing
     * spaces removed. The alternate screen has none.
     */
    public string[] get_scrollback() {
        return device.scrollback.copy();
    }

    /**
     * Whether the alternate screen is shown.
     */
    public bool alternate_screen {
        get { return device.primary != null; }
    }

    /**
     * Where the cursor is, and whether it is shown.
     */
    public bool get_cursor(out int x, out int y) {
        x = device.cursor_x;
        y = device.cursor_y;
        return device.cursor_visible;
    }

    /**
     * Everything written since the last call, for asserting on the escape sequences themselves.
     */
    public string take_output() {
        var output = device.output.str;
        device.output.truncate();
        return output;
    }
}

internal class Glyph.HeadlessDevice : Device {
    public Buffer screen = new Buffer(0, 0);
    // the normal screen while the alternate screen is shown
    public Buffer? primary = null;
    public string[] scrollback = {};
    public StringBuilder output = new StringBuilder();

    public int cursor_x = 0;
    public int cursor_y = 0;
    private int saved_x = 0;
    private int saved_y = 0;
    private Style? saved_style = null;
    private Style? style = null;
    public bool graphemes = false;
    // the hyperlink (OSC 8) text is currently written into
    private string? link = null;
    public bool cursor_visible = true;
    private uint reply_source = 0;
    private StringBuilder replies = new StringBuilder();

    public HeadlessDevice(Terminal terminal) {
        base(terminal);
    }

    public void resize(int columns, int rows) {
        screen.resize(columns, rows);
        primary?.resize(columns, rows);
        cursor_x = cursor_x.clamp(0, int.max(0, columns - 1));
        cursor_y = cursor_y.clamp(0, int.max(0, rows - 1));
    }

    public override void open() throws TerminalError {}

    public override void close() {
        if (reply_source > 0) Source.remove(reply_source);
        reply_source = 0;
        replies.truncate();
    }

    // replies arrive asynchronously, like from a terminal
    private void reply(string data) {
        replies.append(data);
        if (reply_source > 0) return;

        reply_source = Idle.add(() => {
            reply_source = 0;
            var pending = replies.str;
            replies.truncate();
            terminal.receive(pending.data, true);
            return Source.REMOVE;
        });
    }

    // Understands the subset of escape sequences Glyph writes: cursor
    // positioning, erasing, scrolling and SGR. Everything else is ignored.
    public override void write(string data) {
        output.append(data);

        int i = 0;
        while (i < data.length) {
            if (data[i] == 0x1b && i + 1 < data.length && data[i + 1] == '[') {
                var start = i + 2;
                var end = start;
                while (end < data.length && (data[end] < 0x40 || data[end] > 0x7e)) end++;
                if (end >= data.length) return;
                csi(data.substring(start, end - start), data[end]);
                i = end + 1;
                continue;
            }

            if (data[i] == 0x1b && i + 1 < data.length && data[i + 1] == ']') {
                var start = i + 2;
                var end = start;
                while (end < data.length && data[end] != 0x07 && data[end] != 0x1b) end++;
                if (end >= data.length) return;
                osc(data.substring(start, end - start));
                // terminated by BEL or by ESC \
                i = data[end] == 0x07 ? end + 1 : end + 2;
                continue;
            }

            // kitty graphics, which are not interpreted
            if (data[i] == 0x1b && i + 1 < data.length && data[i + 1] == '_') {
                var end = data.index_of("\x1b\\", i);
                if (end < 0) return;
                i = end + 2;
                continue;
            }

            if (data[i] == 0x1b) {
                if (i + 1 < data.length) escape(data[i + 1]);
                i += 2;
                continue;
            }

            if ((uchar)data[i] < 0x20) {
                control(data[i]);
                i++;
                continue;
            }

            var end = i;
            while (end < data.length && (uchar)data[end] >= 0x20) end++;
            print_text(data.substring(i, end - i));
            i = end;
        }
    }

    private void escape(char c) {
        switch (c) {
            case '7':
                saved_x = cursor_x;
                saved_y = cursor_y;
                saved_style = style;
                break;
            case '8':
                cursor_x = saved_x;
                cursor_y = saved_y;
                style = saved_style;
                break;
        }
    }

    private void control(char c) {
        switch (c) {
            case '\r':
                cursor_x = 0;
                break;
            case '\n':
                if (cursor_y < screen.height - 1) {
                    cursor_y++;
                } else {
                    scroll_up();
                }
                break;
        }
    }

    private void scroll_up() {
        if (primary == null) scrollback += line(0);

        var width = screen.width;
        for (int i = 0; i < screen.cells.length - width; i++) {
            screen.cells[i] = screen.cells[i + width];
        }
        for (int i = screen.cells.length - width; i < screen.cells.length; i++) {
            screen.cells[i] = { " ", 1, null, null };
        }
    }

    private string line(int y) {
        var sb = new StringBuilder();
        for (int x = 0; x < screen.width; x++) {
            unowned var grapheme = screen.cells[y * screen.width + x].grapheme;
            if (grapheme != null) sb.append(grapheme);
        }
        return sb.str.chomp();
    }

    private void erase(int from, int to) {
        for (int i = int.max(0, from); i < int.min(to, screen.cells.length); i++) {
            screen.cells[i] = { " ", 1, style, link };
        }
    }

    // like a terminal, which advances by every character unless mode 2027 is on
    private void print_text(string text) {
        if (graphemes) {
            foreach (var cluster in split_graphemes(text)) {
                print_cluster(cluster, cluster_width(cluster, true));
            }
        } else {
            unichar c;
            for (int i = 0; text.get_next_char(ref i, out c);) {
                print_cluster(c.to_string(), char_width(c));
            }
        }
    }

    private void print_cluster(string cluster, int width) {
        if (width == 0) {
            // zero width characters join the cell before the cursor, such as the U+0301 in é
            var index = cursor_y * screen.width + int.min(cursor_x, screen.width) - 1;
            while (index >= cursor_y * screen.width && screen.cells[index].grapheme == null)
                index--;
            if (cursor_x > 0 && cursor_y < screen.height && index >= cursor_y * screen.width) {
                screen.cells[index].grapheme += cluster;
            }
            return;
        }

        screen.set(cursor_x, cursor_y, cluster, width, style, link);
        cursor_x += width;
    }

    // OSC 8 ; params ; url opens a hyperlink, an empty url closes it
    private void osc(string content) {
        var fields = content.split(";", 3);
        if (fields.length == 3 && fields[0] == "8") link = fields[2] != "" ? fields[2] : null;
    }

    private void csi(string params, char final) {
        if (params == "?2027" && (final == 'h' || final == 'l')) {
            graphemes = final == 'h';
            return;
        }
        if (params == "?25" && (final == 'h' || final == 'l')) {
            cursor_visible = final == 'h';
            return;
        }
        if (params == "?1049" && (final == 'h' || final == 'l')) {
            alternate_screen(final == 'h');
            return;
        }
        if (params.has_prefix("?") || params.has_prefix(">") || params.has_prefix("<")) return;

        var fields = params.split(";");
        switch (final) {
            case 'H':
                cursor_y = int.max(1, number(fields, 0)) - 1;
                cursor_x = int.max(1, number(fields, 1)) - 1;
                break;
            case 'A':
                cursor_y = int.max(0, cursor_y - int.max(1, number(fields, 0)));
                break;
            case 'B':
                cursor_y = int.min(screen.height - 1, cursor_y + int.max(1, number(fields, 0)));
                break;
            case 'G':
                cursor_x = int.max(1, number(fields, 0)) - 1;
                break;
            case 'J':
                var cursor = cursor_y * screen.width + cursor_x;
                if (number(fields, 0) == 2) {
                    erase(0, screen.cells.length);
                } else if (number(fields, 0) == 0) {
                    erase(cursor, screen.cells.length);
                }
                break;
            case 'K':
                var start = cursor_y * screen.width;
                if (number(fields, 0) == 2) {
                    erase(start, start + screen.width);
                } else if (number(fields, 0) == 0) {
                    erase(start + cursor_x, start + screen.width);
                }
                break;
            case 'n':
                if (number(fields, 0) == 6) reply("\x1b[%d;%dR".printf(cursor_y + 1, cursor_x + 1));
                break;
            case 'm':
                sgr(fields);
                break;
            case 'c':
                // answer primary device attributes like a terminal without any optional
                // capability, so capability detection finishes
                reply("\x1b[?62c");
                break;
        }
    }

    // like xterm's mode 1049: the cursor is saved and the alternate screen starts out blank
    private void alternate_screen(bool enable) {
        if (enable == (primary != null)) return;

        if (enable) {
            escape('7');
            primary = screen;
            screen = new Buffer(primary.width, primary.height);
        } else {
            screen = primary;
            primary = null;
            escape('8');
        }
    }

    private static int number(string[] fields, int index) {
        return index < fields.length ? int.parse(fields[index]) : 0;
    }

    private void sgr(string[] fields) {
        var fg = style?.fg;
        var bg = style?.bg;
        var attributes = style?.attributes ?? Attributes.NONE;
        var underline = style?.underline ?? Underline.NONE;
        var underline_color = style?.underline_color;

        for (int i = 0; i < fields.length; i++) {
            var code = int.parse(fields[i]);
            switch (code) {
                case 0:
                    fg = bg = underline_color = null;
                    attributes = Attributes.NONE;
                    underline = Underline.NONE;
                    break;
                case 1:
                    attributes |= Attributes.BOLD;
                    break;
                case 2:
                    attributes |= Attributes.DIM;
                    break;
                case 3:
                    attributes |= Attributes.ITALIC;
                    break;
                case 4:
                    // 4:0 to 4:5 select the underline style, 4 alone is a single underline
                    var parts = fields[i].split(":");
                    var kind = parts.length > 1 ? int.parse(parts[1]) : 1;
                    Underline[] kinds = {
                        Underline.NONE,
                        Underline.SINGLE,
                        Underline.DOUBLE,
                        Underline.CURLY,
                        Underline.DOTTED,
                        Underline.DASHED,
                    };
                    underline = kind >= 0 && kind < kinds.length ? kinds[kind] : Underline.SINGLE;
                    break;
                case 24:
                    underline = Underline.NONE;
                    break;
                case 59:
                    underline_color = null;
                    break;
                case 5:
                    attributes |= Attributes.BLINK;
                    break;
                case 7:
                    attributes |= Attributes.REVERSE;
                    break;
                case 9:
                    attributes |= Attributes.STRIKETHROUGH;
                    break;
                case 30:
                case 31:
                case 32:
                case 33:
                case 34:
                case 35:
                case 36:
                case 37:
                    fg = new PaletteColor((uint8)(code - 30));
                    break;
                case 90:
                case 91:
                case 92:
                case 93:
                case 94:
                case 95:
                case 96:
                case 97:
                    fg = new PaletteColor((uint8)(code - 90 + 8));
                    break;
                case 40:
                case 41:
                case 42:
                case 43:
                case 44:
                case 45:
                case 46:
                case 47:
                    bg = new PaletteColor((uint8)(code - 40));
                    break;
                case 100:
                case 101:
                case 102:
                case 103:
                case 104:
                case 105:
                case 106:
                case 107:
                    bg = new PaletteColor((uint8)(code - 100 + 8));
                    break;
                case 39:
                    fg = null;
                    break;
                case 49:
                    bg = null;
                    break;
                case 38:
                case 48:
                case 58:
                    Color? color = null;
                    if (i + 2 < fields.length && fields[i + 1] == "5") {
                        color = new PaletteColor((uint8)int.parse(fields[i + 2]));
                        i += 2;
                    } else if (i + 4 < fields.length && fields[i + 1] == "2") {
                        color = new RgbColor(
                            (uint8)int.parse(fields[i + 2]),
                            (uint8)int.parse(fields[i + 3]),
                            (uint8)int.parse(fields[i + 4])
                        );
                        i += 4;
                    }
                    if (code == 38) {
                        fg = color;
                    } else if (code == 48) {
                        bg = color;
                    } else {
                        underline_color = color;
                    }
                    break;
            }
        }

        var plain =
            fg == null &&
            bg == null &&
            attributes == Attributes.NONE &&
            underline == Underline.NONE &&
            underline_color == null;
        style = plain ? null : new Style(fg, bg, attributes, underline, underline_color);
    }
}
