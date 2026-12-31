/**
 * Determines which characters an [class@Input] takes.
 */
public interface Glyph.InputFormat : Object {
    /**
     * Emit this when the format may accept different characters than before.
     */
    public signal void changed();

    /**
     * Whether `character`, a grapheme cluster, can be inserted between `before` and
     * `after`. Deleting text is always possible, so what is left after that should be
     * acceptable too.
     */
    public abstract bool accepts(string before, string character, string after);
}

/**
 * The numbers a [class@NumberInputFormat] accepts.
 */
public enum Glyph.NumberInputVariant {
    /**
     * Digits with an optional leading minus sign and a decimal point.
     */
    DECIMAL,
    /**
     * Digits with an optional decimal point.
     */
    UNSIGNED_DECIMAL,
    /**
     * Digits with an optional leading minus sign.
     */
    INTEGER,
    /**
     * Only digits.
     */
    UNSIGNED_INTEGER,
}

/**
 * Accepts the characters of a number. The decimal point is a `.` in every locale.
 * The text can be an unfinished number, such as an empty one, `-` or `.`.
 */
public class Glyph.NumberInputFormat : Object, InputFormat {
    private NumberInputVariant _variant = DECIMAL;

    [CCode (notify=false)]
    public NumberInputVariant variant {
        get { return _variant; }
        set {
            if (_variant == value) return;
            _variant = value;
            changed();
            notify_property("variant");
        }
    }

    public NumberInputFormat(NumberInputVariant variant = DECIMAL) {
        Object(variant: variant);
    }

    public bool accepts(string before, string character, string after) {
        // nothing goes before the sign
        if (after.has_prefix("-"))
            return false;

        switch (character) {
            case "-":
                return before == "" && (variant == DECIMAL || variant == INTEGER);
            case ".":
                return (
                    (variant == DECIMAL || variant == UNSIGNED_DECIMAL) &&
                    !before.contains(".") &&
                    !after.contains(".")
                );
            default:
                return character.length == 1 && character[0].isdigit();
        }
    }
}
