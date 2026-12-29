public class Glyph.Edges : Object {
    public int top { get; construct; }
    public int right { get; construct; }
    public int bottom { get; construct; }
    public int left { get; construct; }

    public Edges(int top, int right, int bottom, int left) {
        Object(top: top, right: right, bottom: bottom, left: left);
    }

    public Edges.uniform(int all) {
        Object(top: all, right: all, bottom: all, left: all);
    }

    public Edges.symmetric(int horizontal, int vertical) {
        Object(top: vertical, right: horizontal, bottom: vertical, left: horizontal);
    }

    internal int horizontal() {
        return left + right;
    }

    internal int vertical() {
        return top + bottom;
    }

    internal int along(Orientation orientation) {
        return orientation == Orientation.HORIZONTAL ? horizontal() : vertical();
    }

    internal bool equal(Edges other) {
        return (
            top == other.top && right == other.right && bottom == other.bottom && left == other.left
        );
    }
}

public enum Glyph.Orientation {
    HORIZONTAL,
    VERTICAL;

    internal Orientation opposite() {
        return this == HORIZONTAL ? VERTICAL : HORIZONTAL;
    }
}
