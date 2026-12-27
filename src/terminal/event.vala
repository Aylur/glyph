[Flags]
public enum Glyph.Modifiers {
    NONE = 0,
    SHIFT,
    ALT,
    CTRL,
    SUPER,
    HYPER,
    META,
    CAPS_LOCK,
    NUM_LOCK,
}

/**
 * Keys without a character. Keys that produce a character are
 * [enum@Glyph.Key.CHARACTER] with the character in [property@KeyEvent:codepoint].
 */
public enum Glyph.Key {
    CHARACTER,
    ESCAPE,
    ENTER,
    TAB,
    BACKSPACE,
    INSERT,
    DELETE,
    LEFT,
    RIGHT,
    UP,
    DOWN,
    PAGE_UP,
    PAGE_DOWN,
    HOME,
    END,
    CAPS_LOCK,
    SCROLL_LOCK,
    NUM_LOCK,
    PRINT_SCREEN,
    PAUSE,
    MENU,
    F1,
    F2,
    F3,
    F4,
    F5,
    F6,
    F7,
    F8,
    F9,
    F10,
    F11,
    F12,
}

public enum Glyph.KeyAction {
    PRESS,
    REPEAT,
    RELEASE,
}

public class Glyph.KeyEvent : Object {
    public Key key { get; construct; }

    /**
     * The character of a [enum@Glyph.Key.CHARACTER] key, 0 otherwise. Control
     * characters are reported as their letter with [flags@Modifiers.CTRL].
     */
    public uint codepoint { get; construct; }
    public Modifiers modifiers { get; construct; }
    public KeyAction action { get; construct; }

    /**
     * The text the key would insert, empty when it does not insert any.
     */
    public string text { get; construct; }

    public KeyEvent(Key key, uint codepoint, Modifiers modifiers, KeyAction action, string text) {
        Object(key: key, codepoint: codepoint, modifiers: modifiers, action: action, text: text);
    }

    construct {
        text = text ?? "";
    }

    /**
     * A readable description such as `ctrl+shift+left` or `a`.
     */
    public string to_string() {
        var sb = new StringBuilder();
        if (Modifiers.CTRL in modifiers) sb.append("ctrl+");
        if (Modifiers.ALT in modifiers) sb.append("alt+");
        if (Modifiers.SHIFT in modifiers) sb.append("shift+");
        if (Modifiers.SUPER in modifiers) sb.append("super+");
        if (Modifiers.HYPER in modifiers) sb.append("hyper+");
        if (Modifiers.META in modifiers) sb.append("meta+");

        if (key != Key.CHARACTER) {
            sb.append(((EnumClass)typeof(Key).class_ref()).get_value(key).value_nick);
        } else if (codepoint == ' ') {
            sb.append("space");
        } else {
            sb.append_unichar((unichar)codepoint);
        }
        return sb.str;
    }
}

public enum Glyph.MouseButton {
    NONE,
    LEFT,
    MIDDLE,
    RIGHT,
    WHEEL_UP,
    WHEEL_DOWN,
    WHEEL_LEFT,
    WHEEL_RIGHT,
    BACK,
    FORWARD,
}

public enum Glyph.MouseAction {
    PRESS,
    RELEASE,
    MOTION,

    /**
     * A wheel step, the direction is in [property@MouseEvent:button].
     */
    SCROLL,
}

public class Glyph.MouseEvent : Object {
    public MouseButton button { get; construct; }
    public MouseAction action { get; construct; }

    /**
     * Column of the cell under the pointer, starting at 0.
     */
    public int x { get; construct; }

    /**
     * Row of the cell under the pointer, starting at 0.
     */
    public int y { get; construct; }
    public Modifiers modifiers { get; construct; }

    public MouseEvent(MouseButton button, MouseAction action, int x, int y, Modifiers modifiers) {
        Object(button: button, action: action, x: x, y: y, modifiers: modifiers);
    }
}
