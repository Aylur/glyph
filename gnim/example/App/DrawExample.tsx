import Glyph from "gi://Glyph?version=0.1"

const pinkToGreen = Glyph.GradientColor.new(
  [
    Glyph.RgbColor.hex(0xff388b),
    Glyph.RgbColor.hex(0x6b50ff),
    Glyph.RgbColor.hex(0x12c78f),
  ],
  -45,
)

export function DrawExample() {
  const shadow = { x: 3, y: 1 }
  const pattern = Glyph.Style.parse("fg:mix(bg,fg,0.3)")
  const dimmed = Glyph.Style.parse("fg:mix(bg,fg,0.14)")

  function drawPattern(canvas: Glyph.Canvas) {
    const width = canvas.width - shadow.x
    const height = canvas.height - shadow.y
    canvas.fill(shadow.x, shadow.y, width, height, "𜱂", dimmed)
    canvas.fill(0, 0, width, height, "𜱂", pattern)
  }

  const cards = [
    { name: "Bitter Melon", x: 22, y: 1 },
    { name: "Sriracha", x: 11, y: 5 },
    { name: "Pickles", x: 4, y: 2 },
  ]

  return (
    <Glyph.Viewport hscroll vscroll={false}>
      <Glyph.Container
        halign={Glyph.Align.START}
        layoutManager=<Glyph.FixedLayout />
        widthRequest={45}
        heightRequest={12}
        onDraw={(_, canvas) => drawPattern(canvas)}
      >
        {cards.map(({ name, x, y }) => (
          <Glyph.FixedLayoutChild x={x} y={y}>
            <Glyph.Box
              widthRequest={16}
              heightRequest={5}
              border={Glyph.Border.rounded(
                new Glyph.Style({ fg: pinkToGreen }),
                Glyph.Sides.ALL,
              )}
              onDraw={(_, canvas) =>
                canvas.fill(0, 0, canvas.width, canvas.height, " ", null)
              }
            >
              <Glyph.Text
                hexpand
                halign={Glyph.Align.CENTER}
                valign={Glyph.Align.CENTER}
              >
                {name}
              </Glyph.Text>
            </Glyph.Box>
          </Glyph.FixedLayoutChild>
        ))}
      </Glyph.Container>
    </Glyph.Viewport>
  )
}
