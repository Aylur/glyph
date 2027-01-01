import Glyph from "gi://Glyph?version=0.1"

export function TableExample() {
  const header = ["Planet", "Radius", "Known for", "Day"]
  const rows = [
    header,
    ["Earth", "371 km", "life", "24.0 h"],
    ["Mars", "3390 km", "the tallest volcano", "24.7 h"],
    ["Jupiter", "69911 km", "the Great Red Spot", "9.9 h"],
    ["Saturn", "58232 km", "its rings", "10.7 h"],
  ]

  return (
    <Glyph.Grid
      innerLines={Glyph.GridLines.HEADER | Glyph.GridLines.COLUMNS}
      lines={Glyph.Border.rounded(
        Glyph.Style.parse("fg:black"),
        Glyph.Sides.ALL,
      )}
    >
      {rows.flatMap((cells, row) =>
        cells.map((text, column) => (
          <Glyph.GridLayoutChild row={row} column={column}>
            <Glyph.Box padding={Glyph.Edges.symmetric(1, 0)}>
              <Glyph.Text
                hexpand
                style={row === 0 ? Glyph.Style.parse("bold") : null}
                halign={
                  row === 0
                    ? Glyph.Align.START
                    : column % 2 === 1
                      ? Glyph.Align.END
                      : Glyph.Align.START
                }
              >
                {text}
              </Glyph.Text>
            </Glyph.Box>
          </Glyph.GridLayoutChild>
        )),
      )}
    </Glyph.Grid>
  )
}
