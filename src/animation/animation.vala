public enum Glyph.AnimationState {
    IDLE,
    PAUSED,
    PLAYING,
    FINISHED,
}

/**
 * Called with the animation whenever its value changes, see [method@Animation.set_callback].
 */
public delegate void Glyph.AnimationCallback(Animation animation);

/**
 * A value changing over time, driven by a [class@FrameClock]. Subclasses
 * decide how long it takes and which value it has at each point in time.
 */
public abstract class Glyph.Animation : Object {
    private AnimationCallback? callback;
    private uint tick_id = 0;
    // frame time the animation started at, adjusted for pauses; -1 until the first frame
    private int64 start_time = -1;
    // milliseconds played before the last pause
    private uint paused_at = 0;

    private AnimationState _state = AnimationState.IDLE;
    private double _value = 0;

    public FrameClock clock { get; construct; }

    public AnimationState state {
        get { return _state; }
    }

    public double value {
        get { return _value; }
    }

    /**
     * Emitted when the animation finished playing.
     */
    public signal void done();

    /**
     * Sets the function called whenever the value changes, null for none.
     */
    public void set_callback(owned AnimationCallback? callback) {
        this.callback = (owned)callback;
    }

    /**
     * How long the animation takes in milliseconds.
     */
    protected abstract uint estimate_duration();

    /**
     * The value at `t` milliseconds into the animation.
     */
    protected abstract double calculate_value(uint t);

    /**
     * Starts the animation, from the beginning if it already played.
     */
    public void play() {
        stop_ticking();
        paused_at = 0;
        set_state(AnimationState.PLAYING);
        set_value(calculate_value(0));
        start_ticking();
    }

    /**
     * Stops a playing animation where it is, see [method@Animation.resume].
     */
    public void pause() {
        if (_state != AnimationState.PLAYING) return;

        paused_at = elapsed();
        stop_ticking();
        set_state(AnimationState.PAUSED);
    }

    /**
     * Continues a paused animation where it stopped.
     */
    public void resume() {
        if (_state != AnimationState.PAUSED) return;

        set_state(AnimationState.PLAYING);
        start_ticking();
    }

    /**
     * Stops the animation and returns to its first value.
     */
    public void reset() {
        stop_ticking();
        paused_at = 0;
        set_state(AnimationState.IDLE);
        set_value(calculate_value(0));
    }

    private void start_ticking() {
        start_time = -1;
        tick_id = clock.add_tick_callback(tick);
    }

    private void stop_ticking() {
        if (tick_id > 0) clock.remove_tick_callback(tick_id);
        tick_id = 0;
    }

    private uint elapsed() {
        if (start_time < 0) return paused_at;
        return (uint)((clock.frame_time - start_time) / 1000);
    }

    private bool tick(FrameClock clock) {
        if (start_time < 0) start_time = clock.frame_time - (int64)paused_at * 1000;

        var duration = estimate_duration();
        var t = uint.min(elapsed(), duration);
        var id = tick_id;
        set_value(calculate_value(t));
        // played again, paused or reset by a handler, so this tick is not the animation's anymore
        if (tick_id != id)
            return false;
        if (t < duration) return true;

        tick_id = 0;
        set_state(AnimationState.FINISHED);
        if (tick_id == 0 && _state == AnimationState.FINISHED) done();
        return false;
    }

    private void set_state(AnimationState state) {
        if (_state == state) return;
        _state = state;
        notify_property("state");
    }

    private void set_value(double value) {
        if (_value != value) {
            _value = value;
            notify_property("value");
        }
        if (callback != null) callback(this);
    }

    public override void dispose() {
        stop_ticking();
        base.dispose();
    }
}
