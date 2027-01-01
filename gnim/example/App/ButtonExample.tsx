import Glyph from "gi://Glyph?version=0.1"
import { computed, createState } from "gnim"

const pinkToGreen = Glyph.GradientColor.new(
  [
    Glyph.RgbColor.hex(0xff388b),
    Glyph.RgbColor.hex(0x6b50ff),
    Glyph.RgbColor.hex(0x12c78f),
  ],
  45,
)

export function ButtonExample() {
  const [focused, setFocused] = createState(false)
  const [hovered, setHovered] = createState(false)
  const [count, setCount] = createState(0)

  const border = computed(() => {
    const style = new Glyph.Style({ fg: pinkToGreen })
    return focused() || hovered()
      ? Glyph.Border.heavy(style, Glyph.Sides.ALL)
      : Glyph.Border.rounded(style, Glyph.Sides.ALL)
  })

  return (
    <Glyph.Button
      halign={Glyph.Align.START}
      padding={Glyph.Edges.symmetric(1, 0)}
      border={border}
      onNotifyHasFocus={(self) => setFocused(self.hasFocus)}
      onNotifyHovered={(self) => setHovered(self.hovered)}
      onClicked={() => setCount((count) => count + 1)}
    >
      <Glyph.Text>{count.as((count) => `clicked ${count} times`)}</Glyph.Text>
    </Glyph.Button>
  )
}
