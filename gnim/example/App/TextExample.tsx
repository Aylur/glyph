import { t } from "../app"
import { fmt } from "gnim/intl"
import Glyph from "gi://Glyph?version=0.1"
import { GnimNode } from "gnim"

export function TextExample() {
  const text = t(
    "Text wraps and is made of spans, which can be <b>bold</b>, <c>colored</c> or a <l>link</l>",
  )

  return (
    <Glyph.Text wrap hexpand>
      {fmt(text, {
        b: (content: GnimNode) => (
          <Glyph.Span style=<Glyph.Style attributes={Glyph.Attributes.BOLD} />>
            {content}
          </Glyph.Span>
        ),
        c: (content: GnimNode) => (
          <Glyph.Span
            style=<Glyph.Style
              fg={Glyph.PaletteColor.ansi(Glyph.AnsiColor.BLUE)}
            />
          >
            {content}
          </Glyph.Span>
        ),
        l: (content: GnimNode) => (
          <Glyph.Span link="https://example.com">{content}</Glyph.Span>
        ),
      })}
    </Glyph.Text>
  )
}
