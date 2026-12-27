public class Glyph.KeyController : EventController {
    /**
     * Emitted for key presses and repeats. Return true to stop the event.
     */
    public signal bool key_pressed(KeyEvent event);

    /**
     * Emitted for key releases. Return true to stop the event.
     */
    public signal bool key_released(KeyEvent event);
}
