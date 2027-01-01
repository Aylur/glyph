import Glyph from "gi://Glyph?version=0.1"
import { createState } from "gnim"

export function SliderExample() {
  const [lower, setLower] = createState(0.2)
  const [upper, setUpper] = createState(0.4)
  const [lowerActive, setLowerActive] = createState(false)
  const [upperActive, setUpperActive] = createState(false)

  return (
    <Glyph.Slider halign={Glyph.Align.START} widthRequest={40}>
      <Glyph.Box orientation={Glyph.Orientation.VERTICAL}>
        <Glyph.Track grapheme="─" style={Glyph.Style.parse("fg:bright-black")}>
          <Glyph.Fill grapheme="─" style={Glyph.Style.parse("fg:blue")} />
          <Glyph.Thumb
            value={lower}
            onNotifyValue={(self) => setLower(self.value)}
            style={lowerActive.as((active) =>
              active ? Glyph.Style.parse("fg:blue") : null,
            )}
            onNotifyHasFocus={(self) => setLowerActive(self.hasFocus)}
          />
          <Glyph.Thumb
            value={upper}
            onNotifyValue={(self) => setUpper(self.value)}
            style={upperActive.as((active) =>
              active ? Glyph.Style.parse("fg:blue") : null,
            )}
            onNotifyHasFocus={(self) => setUpperActive(self.hasFocus)}
          />
        </Glyph.Track>
        <Glyph.Text>
          {lower.as((v) => v.toFixed(2))}
          {" - "}
          {upper.as((v) => v.toFixed(2))}
        </Glyph.Text>
      </Glyph.Box>
    </Glyph.Slider>
  )
}
