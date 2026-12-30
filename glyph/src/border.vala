[Flags]
public enum Glyph.Sides {
    NONE = 0,
    LEFT,
    RIGHT,
    TOP,
    BOTTOM,
    ALL = 15,
}

/**
 * Characters drawn around a widget's padding box, each a space by default. Null
 * where a border is accepted means no border.
 *
 * A side with more than one character repeats them from left to right or from top
 * to bottom.
 */
public class Glyph.Border : Object {
    // these are fields because valac ignores the default of construct only property
    // https://gitlab.gnome.org/GNOME/vala/-/work_items/1611

    private string _top = " ";
    private string _bottom = " ";
    private string _left = " ";
    private string _right = " ";
    private string _top_left = " ";
    private string _top_right = " ";
    private string _bottom_left = " ";
    private string _bottom_right = " ";
    private string _top_tee = " ";
    private string _bottom_tee = " ";
    private string _left_tee = " ";
    private string _right_tee = " ";
    private string _cross = " ";

    /**
     * The sides to draw. Each takes one cell, the others take no space.
     */
    public Sides sides { get; construct; default = ALL; }

    public string top {
        get { return _top; }
        construct { if (value != null) _top = value; }
    }

    public string bottom {
        get { return _bottom; }
        construct { if (value != null) _bottom = value; }
    }

    public string left {
        get { return _left; }
        construct { if (value != null) _left = value; }
    }

    public string right {
        get { return _right; }
        construct { if (value != null) _right = value; }
    }

    /**
     * Drawn when the border has both sides that meet in the corner. With only one of
     * them that side extends into the corner.
     */
    public string top_left {
        get { return _top_left; }
        construct { if (value != null) _top_left = value; }
    }

    public string top_right {
        get { return _top_right; }
        construct { if (value != null) _top_right = value; }
    }

    public string bottom_left {
        get { return _bottom_left; }
        construct { if (value != null) _bottom_left = value; }
    }

    public string bottom_right {
        get { return _bottom_right; }
        construct { if (value != null) _bottom_right = value; }
    }

    /**
     * Where the lines of a [class@Grid] meet:
     *
     *  - `top_tee`: at the top side, such as `┬`
     *  - `bottom_tee`: at the bottom side, such as `┴`
     *  - `left_tee`: at the left side, such as `├`
     *  - `right_tee`: at the right side, such as `┤`
     *  - `cross`: between four cells, such as `┼`
     */
    public string top_tee {
        get { return _top_tee; }
        construct { if (value != null) _top_tee = value; }
    }

    public string bottom_tee {
        get { return _bottom_tee; }
        construct { if (value != null) _bottom_tee = value; }
    }

    public string left_tee {
        get { return _left_tee; }
        construct { if (value != null) _left_tee = value; }
    }

    public string right_tee {
        get { return _right_tee; }
        construct { if (value != null) _right_tee = value; }
    }

    public string cross {
        get { return _cross; }
        construct { if (value != null) _cross = value; }
    }

    public Style? style { get; construct; }

    public Border(Style? style = null, Sides sides = ALL) {
        Object(style: style, sides: sides);
    }

    // the cells a side takes
    internal int thickness(Sides side) {
        return side in sides ? 1 : 0;
    }

    public Border.single(Style? style = null, Sides sides = ALL) {
        Object(
            style: style,
            sides: sides,
            top: "─",
            bottom: "─",
            left: "│",
            right: "│",
            top_left: "┌",
            top_right: "┐",
            bottom_left: "└",
            bottom_right: "┘",
            top_tee: "┬",
            bottom_tee: "┴",
            left_tee: "├",
            right_tee: "┤",
            cross: "┼"
        );
    }

    public Border.rounded(Style? style = null, Sides sides = ALL) {
        Object(
            style: style,
            sides: sides,
            top: "─",
            bottom: "─",
            left: "│",
            right: "│",
            top_left: "╭",
            top_right: "╮",
            bottom_left: "╰",
            bottom_right: "╯",
            top_tee: "┬",
            bottom_tee: "┴",
            left_tee: "├",
            right_tee: "┤",
            cross: "┼"
        );
    }

    public Border.double(Style? style = null, Sides sides = ALL) {
        Object(
            style: style,
            sides: sides,
            top: "═",
            bottom: "═",
            left: "║",
            right: "║",
            top_left: "╔",
            top_right: "╗",
            bottom_left: "╚",
            bottom_right: "╝",
            top_tee: "╦",
            bottom_tee: "╩",
            left_tee: "╠",
            right_tee: "╣",
            cross: "╬"
        );
    }

    public Border.heavy(Style? style = null, Sides sides = ALL) {
        Object(
            style: style,
            sides: sides,
            top: "━",
            bottom: "━",
            left: "┃",
            right: "┃",
            top_left: "┏",
            top_right: "┓",
            bottom_left: "┗",
            bottom_right: "┛",
            top_tee: "┳",
            bottom_tee: "┻",
            left_tee: "┣",
            right_tee: "┫",
            cross: "╋"
        );
    }

    /**
     * A border of `+`, `-` and `|`, for terminals and fonts without box drawing
     * characters.
     */
    public Border.ascii(Style? style = null, Sides sides = ALL) {
        Object(
            style: style,
            sides: sides,
            top: "-",
            bottom: "-",
            left: "|",
            right: "|",
            top_left: "+",
            top_right: "+",
            bottom_left: "+",
            bottom_right: "+",
            top_tee: "+",
            bottom_tee: "+",
            left_tee: "+",
            right_tee: "+",
            cross: "+"
        );
    }
}
