[Flags]
public enum Glyph.Sides {
    LEFT,
    RIGHT,
    TOP,
    BOTTOM,
    ALL = 15;

    internal string? pick(Sides side, string character) {
        return side in this ? character : null;
    }
}

/**
 * Characters drawn around a widget's padding box. Every side takes one cell,
 * except those that are null, which take no space. Null where a border is
 * accepted means no border.
 *
 * Sides with more than one character repeat them, from left to right or from
 * top to bottom.
 */
public class Glyph.Border : Object {
    public string? top { get; construct; }
    public string? bottom { get; construct; }
    public string? left { get; construct; }
    public string? right { get; construct; }

    /**
     * Drawn when the border has both of the sides meeting in the corner. With
     * only one of them that side takes up the corner.
     */
    public string? top_left { get; construct; }
    public string? top_right { get; construct; }
    public string? bottom_left { get; construct; }
    public string? bottom_right { get; construct; }
    public Style? style { get; construct; }

    public Border(Style? style = null) {
        Object(style: style);
    }

    // the cells a side takes
    internal int thickness(Sides side) {
        switch (side) {
            case Sides.LEFT:
                return left != null ? 1 : 0;
            case Sides.RIGHT:
                return right != null ? 1 : 0;
            case Sides.TOP:
                return top != null ? 1 : 0;
            case Sides.BOTTOM:
                return bottom != null ? 1 : 0;
            default:
                return_val_if_reached(0);
        }
    }

    public Border.single(Style? style = null, Sides sides = Sides.ALL) {
        Object(
            style: style,
            top: sides.pick(Sides.TOP, "─"),
            bottom: sides.pick(Sides.BOTTOM, "─"),
            left: sides.pick(Sides.LEFT, "│"),
            right: sides.pick(Sides.RIGHT, "│"),
            top_left: "┌",
            top_right: "┐",
            bottom_left: "└",
            bottom_right: "┘"
        );
    }

    public Border.rounded(Style? style = null, Sides sides = Sides.ALL) {
        Object(
            style: style,
            top: sides.pick(Sides.TOP, "─"),
            bottom: sides.pick(Sides.BOTTOM, "─"),
            left: sides.pick(Sides.LEFT, "│"),
            right: sides.pick(Sides.RIGHT, "│"),
            top_left: "╭",
            top_right: "╮",
            bottom_left: "╰",
            bottom_right: "╯"
        );
    }

    public Border.double(Style? style = null, Sides sides = Sides.ALL) {
        Object(
            style: style,
            top: sides.pick(Sides.TOP, "═"),
            bottom: sides.pick(Sides.BOTTOM, "═"),
            left: sides.pick(Sides.LEFT, "║"),
            right: sides.pick(Sides.RIGHT, "║"),
            top_left: "╔",
            top_right: "╗",
            bottom_left: "╚",
            bottom_right: "╝"
        );
    }

    public Border.heavy(Style? style = null, Sides sides = Sides.ALL) {
        Object(
            style: style,
            top: sides.pick(Sides.TOP, "━"),
            bottom: sides.pick(Sides.BOTTOM, "━"),
            left: sides.pick(Sides.LEFT, "┃"),
            right: sides.pick(Sides.RIGHT, "┃"),
            top_left: "┏",
            top_right: "┓",
            bottom_left: "┗",
            bottom_right: "┛"
        );
    }

    /**
     * `+-|` only, for terminals and fonts without box drawing characters.
     */
    public Border.ascii(Style? style = null, Sides sides = Sides.ALL) {
        Object(
            style: style,
            top: sides.pick(Sides.TOP, "-"),
            bottom: sides.pick(Sides.BOTTOM, "-"),
            left: sides.pick(Sides.LEFT, "|"),
            right: sides.pick(Sides.RIGHT, "|"),
            top_left: "+",
            top_right: "+",
            bottom_left: "+",
            bottom_right: "+"
        );
    }

    /**
     * Half blocks along the outer edge of the border, ▛▀▜.
     */
    public Border.outer_half_block(Style? style = null, Sides sides = Sides.ALL) {
        Object(
            style: style,
            top: sides.pick(Sides.TOP, "▀"),
            bottom: sides.pick(Sides.BOTTOM, "▄"),
            left: sides.pick(Sides.LEFT, "▌"),
            right: sides.pick(Sides.RIGHT, "▐"),
            top_left: "▛",
            top_right: "▜",
            bottom_left: "▙",
            bottom_right: "▟"
        );
    }

    /**
     * Half blocks along the inner edge of the border, next to the content, ▗▄▖.
     */
    public Border.inner_half_block(Style? style = null, Sides sides = Sides.ALL) {
        Object(
            style: style,
            top: sides.pick(Sides.TOP, "▄"),
            bottom: sides.pick(Sides.BOTTOM, "▀"),
            left: sides.pick(Sides.LEFT, "▐"),
            right: sides.pick(Sides.RIGHT, "▌"),
            top_left: "▗",
            top_right: "▖",
            bottom_left: "▝",
            bottom_right: "▘"
        );
    }
}
