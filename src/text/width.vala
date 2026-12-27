namespace Glyph {
    internal int char_width(unichar c) {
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
        if (cluster.contains("\xef\xb8\x8f"))
            return 2; // VS16, emoji presentation
        if (cluster.contains("\xef\xb8\x8e"))
            return 1; // VS15, text presentation
        if (first >= 0x1f1e6 && first <= 0x1f1ff && cluster.char_count() == 2)
            return 2; // flags
        return char_width(first);
    }

    internal int text_width(string text, bool graphemes) {
        var width = 0;
        foreach (var cluster in split_graphemes(text)) {
            width += cluster_width(cluster, graphemes);
        }
        return width;
    }
}
