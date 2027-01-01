import Glyph from "gi://Glyph?version=0.1"

export function BoxExample() {
  return (
    <Glyph.Box
      spacing={1}
      homogeneous
      padding={Glyph.Edges.symmetric(1, 0)}
      border={Glyph.Border.heavy(
        Glyph.Style.parse("fg:black"),
        Glyph.Sides.LEFT | Glyph.Sides.RIGHT,
      )}
    >
      <Glyph.Text>one</Glyph.Text>
      <Glyph.Text>two</Glyph.Text>
      <Glyph.Text>three</Glyph.Text>
    </Glyph.Box>
  )
}
