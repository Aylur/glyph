/**
 * An easing curve from (0, 0) to (1, 1) with the control points (x0, y0) and
 * (x1, y1), like CSS `cubic-bezier()`. Immutable.
 */
public class Glyph.CubicBezier : Object {
    public double x0 { get; construct; }
    public double y0 { get; construct; }
    public double x1 { get; construct; }
    public double y1 { get; construct; }

    public CubicBezier(double x0, double y0, double x1, double y1) {
        Object(x0: x0, y0: y0, x1: x1, y1: y1);
    }

    public CubicBezier.linear() {
        Object(x0: 0.0, y0: 0.0, x1: 1.0, y1: 1.0);
    }

    public CubicBezier.ease() {
        Object(x0: 0.25, y0: 0.1, x1: 0.25, y1: 1.0);
    }

    public CubicBezier.ease_in() {
        Object(x0: 0.42, y0: 0.0, x1: 1.0, y1: 1.0);
    }

    public CubicBezier.ease_out() {
        Object(x0: 0.0, y0: 0.0, x1: 0.58, y1: 1.0);
    }

    public CubicBezier.ease_in_out() {
        Object(x0: 0.42, y0: 0.0, x1: 0.58, y1: 1.0);
    }

    // one coordinate of the curve at `s`, given the coordinates of the two control points
    private static double curve(double s, double c0, double c1) {
        var r = 1 - s;
        return 3 * r * r * s * c0 + 3 * r * s * s * c1 + s * s * s;
    }

    private static double slope(double s, double c0, double c1) {
        var r = 1 - s;
        return 3 * r * r * c0 + 6 * r * s * (c1 - c0) + 3 * s * s * (1 - c1);
    }

    // the eased progress for `t`, the progress in time from 0 to 1
    internal double transform(double t) {
        if (t <= 0) return 0;
        if (t >= 1) return 1;

        var s = t;
        for (int i = 0; i < 8; i++) {
            var error = curve(s, x0, x1) - t;
            if (error.abs() < 1e-7) return curve(s, y0, y1);
            var d = slope(s, x0, x1);
            if (d.abs() < 1e-6) break;
            s -= error / d;
        }

        double low = 0, high = 1;
        s = t;
        for (int i = 0; i < 50; i++) {
            var x = curve(s, x0, x1);
            if ((x - t).abs() < 1e-7) break;
            if (x < t) {
                low = s;
            } else {
                high = s;
            }
            s = (low + high) / 2;
        }
        return curve(s, y0, y1);
    }
}
