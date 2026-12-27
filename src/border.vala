/**
 * Characters drawn around a widget's padding box. Takes one cell on every side;
 * null where a border is accepted means no border.
 */
public class Glyph.Border : Object {
    public string top { get; construct; }
    public string bottom { get; construct; }
    public string left { get; construct; }
    public string right { get; construct; }
    public string top_left { get; construct; }
    public string top_right { get; construct; }
    public string bottom_left { get; construct; }
    public string bottom_right { get; construct; }
    public Style? style { get; construct; }

    public Border(Style? style = null) {
        Object(style: style);
    }

    construct {
        top = top ?? " ";
        bottom = bottom ?? " ";
        left = left ?? " ";
        right = right ?? " ";
        top_left = top_left ?? " ";
        top_right = top_right ?? " ";
        bottom_left = bottom_left ?? " ";
        bottom_right = bottom_right ?? " ";
    }

    public Border.single(Style? style = null) {
        Object(
            style: style,
            top: "─",
            bottom: "─",
            left: "│",
            right: "│",
            top_left: "┌",
            top_right: "┐",
            bottom_left: "└",
            bottom_right: "┘"
        );
    }

    public Border.rounded(Style? style = null) {
        Object(
            style: style,
            top: "─",
            bottom: "─",
            left: "│",
            right: "│",
            top_left: "╭",
            top_right: "╮",
            bottom_left: "╰",
            bottom_right: "╯"
        );
    }

    public Border.double(Style? style = null) {
        Object(
            style: style,
            top: "═",
            bottom: "═",
            left: "║",
            right: "║",
            top_left: "╔",
            top_right: "╗",
            bottom_left: "╚",
            bottom_right: "╝"
        );
    }

    public Border.heavy(Style? style = null) {
        Object(
            style: style,
            top: "━",
            bottom: "━",
            left: "┃",
            right: "┃",
            top_left: "┏",
            top_right: "┓",
            bottom_left: "┗",
            bottom_right: "┛"
        );
    }

    /**
     * `+-|` only, for terminals and fonts without box drawing characters.
     */
    public Border.ascii(Style? style = null) {
        Object(
            style: style,
            top: "-",
            bottom: "-",
            left: "|",
            right: "|",
            top_left: "+",
            top_right: "+",
            bottom_left: "+",
            bottom_right: "+"
        );
    }

    /**
     * Half blocks along the outer edge of the border, ▛▀▜.
     */
    public Border.outer_half_block(Style? style = null) {
        Object(
            style: style,
            top: "▀",
            bottom: "▄",
            left: "▌",
            right: "▐",
            top_left: "▛",
            top_right: "▜",
            bottom_left: "▙",
            bottom_right: "▟"
        );
    }

    /**
     * Half blocks along the inner edge of the border, next to the content, ▗▄▖.
     */
    public Border.inner_half_block(Style? style = null) {
        Object(
            style: style,
            top: "▄",
            bottom: "▀",
            left: "▐",
            right: "▌",
            top_left: "▗",
            top_right: "▖",
            bottom_left: "▝",
            bottom_right: "▘"
        );
    }
}
