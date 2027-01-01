import Glyph from "gi://Glyph?version=0.1"
import { computed, createState, onCleanup } from "gnim"

const c1 = Glyph.PaletteColor.ansi(Glyph.AnsiColor.MAGENTA)
const c2 = Glyph.PaletteColor.ansi(Glyph.AnsiColor.CYAN)

export function MeterExample() {
  const [value, setValue] = createState(0)
  const label = computed(() => `${Math.round(value() * 100)}%`)

  const timeout = setInterval(() => setValue((v) => (v + 0.01) % 1), 100)
  onCleanup(() => clearInterval(timeout))

  return (
    <Glyph.Box
      halign={Glyph.Align.START}
      orientation={Glyph.Orientation.VERTICAL}
    >
      <Glyph.Meter value={value} widthRequest={40}>
        <Glyph.Track style={Glyph.Style.parse("bg:bright-black")}>
          <Glyph.Fill
            onStyleCell={(_, cell, length) =>
              new Glyph.Style({
                fg: Glyph.MixColor.new(c1, c2, cell / (length - 1)),
              })
            }
          />
          <Glyph.Text halign={Glyph.Align.CENTER}>{label}</Glyph.Text>
        </Glyph.Track>
      </Glyph.Meter>
      <Glyph.Meter value={value} widthRequest={40}>
        <Glyph.Track grapheme="─" style={Glyph.Style.parse("fg:bright-black")}>
          <Glyph.Fill
            grapheme="🬋"
            onStyleCell={(_, cell, length) =>
              new Glyph.Style({
                fg: Glyph.MixColor.new(c2, c1, cell / (length - 1)),
              })
            }
          />
          <Glyph.Text halign={Glyph.Align.CENTER}>{label}</Glyph.Text>
        </Glyph.Track>
      </Glyph.Meter>
    </Glyph.Box>
  )
}
