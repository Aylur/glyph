namespace Glyph {
    internal const int TAB_WIDTH = 8;

    // cells a tab at `column` takes to reach the next tab stop
    internal int tab_advance(int column) {
        return TAB_WIDTH - column % TAB_WIDTH;
    }

    // C0 and C1 control characters, which a terminal acts on instead of showing
    internal bool is_control(unichar c) {
        return c < 0x20 || (c >= 0x7f && c < 0xa0);
    }

    internal bool is_newline(string cluster) {
        switch (cluster.get_char()) {
            case '\n':
            case '\r':
            case '\v':
            case '\f':
            case 0x85: // NEL, next line
            case 0x2028: // LS, line separator
            case 0x2029: // PS, paragraph separator
                return true;
            default:
                return false;
        }
    }

    internal int char_width(unichar c) {
        // without a width they are never drawn, so text cannot smuggle escape sequences
        if (is_control(c))
            return 0;
        if (c.iszerowidth()) return 0;
        if (c.iswide()) return 2;
        return 1;
    }

    /**
     * Splits `text` into grapheme clusters (UAX #29).
     */
    internal string[] split_graphemes(string text) {
        var length = text.length;
        if (length == 0) return {};

        var breaks = new char[length];
        Unibreak.set_graphemebreaks_utf8(text.data, length, null, breaks);

        string[] clusters = {};
        var start = 0;
        for (int i = 0; i < length; i++) {
            if (breaks[i] == Unibreak.GRAPHEMEBREAK_BREAK || i == length - 1) {
                clusters += text.substring(start, i + 1 - start);
                start = i + 1;
            }
        }
        return clusters;
    }

    /**
     * Number of cells a grapheme cluster takes. Terminals that segment graphemes
     * (mode 2027) give a cluster the width of its first character, widened or
     * narrowed by a variation selector; other terminals advance by every character.
     */
    internal int cluster_width(string cluster, bool graphemes) {
        if (!graphemes) {
            var width = 0;
            unichar c;
            for (int i = 0; cluster.get_next_char(ref i, out c);) {
                width += char_width(c);
            }
            return width;
        }

        var first = cluster.get_char();
        // VS16 (U+FE0F) asks for emoji presentation, ❤ becomes ❤️
        if (cluster.contains("\ufe0f"))
            return 2;
        // VS15 (U+FE0E) asks for text presentation, ❤️ becomes ❤︎
        if (cluster.contains("\ufe0e"))
            return 1;
        // a pair of regional indicators 🇦 to 🇿 is a flag, 🇩 + 🇪 is 🇩🇪
        if (first >= 0x1f1e6 && first <= 0x1f1ff && cluster.char_count() == 2)
            return 2;
        return char_width(first);
    }

    internal int text_width(string text, bool graphemes) {
        var width = 0;
        foreach (var cluster in split_graphemes(text)) {
            width += cluster_width(cluster, graphemes);
        }
        return width;
    }

    internal int widest_cluster(string text, bool graphemes) {
        var widest = 0;
        foreach (var cluster in split_graphemes(text)) {
            widest = int.max(widest, cluster_width(cluster, graphemes));
        }
        return widest;
    }
}
