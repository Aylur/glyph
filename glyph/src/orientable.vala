/**
 * Something laid out along an axis that can be changed.
 */
public interface Glyph.Orientable : Object {
    /**
     * The axis, horizontal by default for everything but [class@ListView].
     */
    public abstract Orientation orientation { get; set; }
}
