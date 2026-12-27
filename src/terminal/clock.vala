/**
 * Called once per frame while it is added, see [method@FrameClock.add_tick_callback].
 * [property@FrameClock:frame-time] is the time of the frame. Return false to
 * remove the callback.
 */
public delegate bool Glyph.TickCallback(FrameClock clock);

private class Glyph.Tick {
    public uint id;
    public TickCallback callback;

    public Tick(uint id, owned TickCallback callback) {
        this.id = id;
        this.callback = (owned)callback;
    }
}

/**
 * Paces the frames of a [class@Terminal]. Each frame first runs the tick
 * callbacks, where animations update widgets, and then lets every
 * [class@Root] on the terminal draw, so their changes show in the same frame.
 *
 * Frames come continuously while tick callbacks are added, and otherwise
 * only when requested, for example when a widget changes.
 */
public class Glyph.FrameClock : Object {
    // the frame interval while tick callbacks run, about 60 frames per second
    private const uint TICK_INTERVAL_MS = 16;

    private GenericArray<Tick> ticks = new GenericArray<Tick>();
    private uint next_tick_id = 1;
    private uint source = 0;
    private bool in_frame = false;
    private int64 _frame_time = 0;

    /**
     * The monotonic time of the current or last frame in microseconds.
     */
    public int64 frame_time {
        get { return _frame_time; }
    }

    internal signal void paint();

    public uint add_tick_callback(owned TickCallback callback) {
        var tick = new Tick(next_tick_id++, (owned)callback);
        ticks.add(tick);
        request_frame();
        return tick.id;
    }

    public void remove_tick_callback(uint id) {
        for (uint i = 0; i < ticks.length; i++) {
            if (ticks[i].id == id) {
                ticks.remove_index(i);
                return;
            }
        }
    }

    /**
     * Schedules a frame, unless one is already scheduled or running.
     */
    public void request_frame() {
        if (source > 0 || in_frame) return;
        source = Idle.add(frame, Priority.DEFAULT_IDLE);
    }

    private bool frame() {
        source = 0;
        in_frame = true;
        _frame_time = GLib.get_monotonic_time();

        // callbacks may add or remove callbacks while they run
        var running = ticks.copy((tick) => tick);
        foreach (var tick in running) {
            if (!tick.callback(this)) remove_tick_callback(tick.id);
        }

        paint();
        in_frame = false;

        if (ticks.length > 0) source = Timeout.add(TICK_INTERVAL_MS, frame);
        return Source.REMOVE;
    }

    public override void dispose() {
        if (source > 0) Source.remove(source);
        source = 0;
        base.dispose();
    }
}
