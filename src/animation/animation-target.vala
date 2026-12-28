/**
 * What an [class@Animation] applies its value to, see [property@Animation:target].
 */
public abstract class Glyph.AnimationTarget : Object {
    /**
     * Called by the animation whenever its value changes.
     */
    public abstract void set_value(double value);
}

public delegate void Glyph.AnimationTargetFunc(double value);

/**
 * Calls a function with the value of the animation.
 */
public class Glyph.CallbackAnimationTarget : AnimationTarget {
    private AnimationTargetFunc? callback;

    public CallbackAnimationTarget(owned AnimationTargetFunc callback) {
        Object();
        this.callback = (owned)callback;
    }

    public override void set_value(double value) {
        // null when constructed without the constructor
        if (callback != null)
            callback(value);
    }
}
