/**
 * Measures the content box of `widget`, see [vfunc@LayoutManager.measure].
 */
public delegate void Glyph.CustomMeasureFunc(
    Widget widget,
    Orientation orientation,
    int for_size,
    out int minimum,
    out int natural
);

/**
 * Places the children of `widget`, see [vfunc@LayoutManager.allocate].
 */
public delegate void Glyph.CustomAllocateFunc(Widget widget, int width, int height);

/**
 * A layout made of two functions, for layouts that need no properties or
 * settings for their children.
 */
public class Glyph.CustomLayout : LayoutManager {
    // null when constructed without the constructor
    private CustomMeasureFunc? measure_func;
    private CustomAllocateFunc? allocate_func;

    public CustomLayout(owned CustomMeasureFunc measure, owned CustomAllocateFunc allocate) {
        Object();
        measure_func = (owned)measure;
        allocate_func = (owned)allocate;
    }

    public override void measure(
        Widget widget,
        Orientation orientation,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 0;
        if (measure_func != null)
            measure_func(widget, orientation, for_size, out minimum, out natural);
    }

    public override void allocate(Widget widget, int width, int height) {
        if (allocate_func != null) allocate_func(widget, width, height);
    }
}
