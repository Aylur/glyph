/**
 * An animation showing that something is going on. It only runs while it is
 * drawn, and spinners with the same interval and number of frames turn in step.
 */
public class Glyph.Spinner : Widget {
    private uint source = 0;
    private uint step = 0;
    private int64 step_time = 0;
    // set from a step until it is drawn, which shows that step even when it is drawn late
    private bool stepped = false;

    /**
     * The texts shown one after the other, those of [ctor@Spinner.dots] by default.
     */
    public string[] frames { get; set; }

    /**
     * How long each frame is shown in milliseconds.
     */
    public uint interval { get; set; default = 80; }

    public Style? style { get; set; }

    /**
     * Emitted before the next frame is drawn, to change how it looks, for
     * example its [property@Spinner:style]. `step` goes up from frame to frame
     * without starting over with [property@Spinner:frames]: the text shown is
     * the one at `step % frames.length`. Not emitted for the frame shown when the
     * spinner first appears.
     */
    public signal void frame(uint step);

    public Spinner(string[] frames) {
        Object(frames: frames);
    }

    /**
     * `⠋⠙⠹⠸⠼⠴⠦⠧⠇⠏`
     */
    public Spinner.dots() {
        Object();
    }

    /**
     * `⣾⣽⣻⢿⡿⣟⣯⣷`
     */
    public Spinner.dots2() {
        Object(frames: new string[] { "⣾", "⣽", "⣻", "⢿", "⡿", "⣟", "⣯", "⣷" });
    }

    /**
     * `|/-\`
     */
    public Spinner.line() {
        Object(frames: new string[] { "|", "/", "-", "\\" }, interval: 130);
    }

    /**
     * `◜◠◝◞◡◟`
     */
    public Spinner.arc() {
        Object(frames: new string[] { "◜", "◠", "◝", "◞", "◡", "◟" }, interval: 100);
    }

    /**
     * A dot growing into an asterisk and back, `·✢✳✶✻✽`.
     */
    public Spinner.asterisk() {
        Object(
            frames: new string[] { "·", "✢", "✳", "✶", "✻", "✽", "✻", "✶", "✳", "✢" },
            interval: 120
        );
    }

    /**
     * Three dots, a large one moving back and forth between them, `●∙∙`.
     */
    public Spinner.points() {
        Object(frames: new string[] { "●∙∙", "∙●∙", "∙∙●", "∙●∙" }, interval: 180);
    }

    construct {
        frames = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" };
        notify["frames"].connect(() => queue_resize());
        notify["interval"].connect(() => queue_draw());
        notify["style"].connect(() => queue_draw());
    }

    protected override void measure_content(
        Orientation measured,
        int for_size,
        out int minimum,
        out int natural
    ) {
        minimum = natural = 1;
        if (measured == Orientation.VERTICAL) return;

        var terminal = get_terminal();
        var graphemes = terminal != null && terminal.grapheme_clusters;
        // the widest frame, so the layout does not change while spinning
        foreach (var frame in frames)
            natural = int.max(natural, text_width(frame, graphemes));
        minimum = natural;
    }

    protected override void snapshot(Canvas canvas) {
        var terminal = get_terminal();
        if (frames.length == 0 || terminal == null) return;

        if (source == 0 && !stepped) {
            step_time = terminal.frame_clock.frame_time;
            step = (uint)(step_time / duration());
        }
        stepped = false;
        canvas.print(0, 0, frames[step % frames.length], style);

        // scheduled by drawing, so a hidden or removed spinner stops by itself
        if (source > 0 || get_root() == null)
            return;
        var left = duration() - GLib.get_monotonic_time() % duration();
        source = Timeout.add((uint)(left / 1000) + 1, next_step);
    }

    private int64 duration() {
        return (int64)uint.max(1, interval) * 1000;
    }

    private bool next_step() {
        source = 0;
        if (get_root() == null || !is_drawn()) return Source.REMOVE;

        // counted from the last step instead of from 0, so changing the interval does not jump
        var time = GLib.get_monotonic_time();
        step += (uint)int64.max(1, time / duration() - step_time / duration());
        step_time = time;
        stepped = true;
        frame(step);
        queue_draw();
        return Source.REMOVE;
    }

    public override void dispose() {
        if (source > 0) Source.remove(source);
        source = 0;
        base.dispose();
    }
}
