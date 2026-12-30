/**
 * Reports mouse wheel steps.
 */
public class Glyph.ScrollController : EventController {
    /**
     * `dx` is -1 for left and 1 for right, `dy` is -1 for up and 1 for down. Return
     * true to stop the event.
     */
    public signal bool scroll(int dx, int dy);
}
