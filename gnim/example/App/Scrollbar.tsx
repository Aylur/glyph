import Glyph from "gi://Glyph?version=0.1"
import { type Accessor, bind, computed } from "gnim"

export function Scrollbar(props: {
  target: Accessor<Glyph.Scrollable | null>
  halign?: Glyph.Align
}) {
  const read = (get: (target: Glyph.Scrollable) => Accessor<number>) =>
    computed(() => {
      const target = props.target()
      return target ? get(target)() : 0
    })
  const max = read((target) => bind(target, "max-scroll-y"))

  return (
    // keeps its column when everything fits, so the content does not shift
    <Glyph.Slider
      inverted
      orientation={Glyph.Orientation.VERTICAL}
      halign={props.halign ?? Glyph.Align.FILL}
      widthRequest={1}
      step={1}
      maxValue={max}
      pageSize={read((target) => bind(target, "view-height"))}
    >
      <Glyph.Track
        visible={max.as((max) => max > 0)}
        grapheme="🮇"
        style={Glyph.Style.parse("fg:bright-black")}
      >
        <Glyph.Thumb
          focusable={false}
          grapheme="🮈"
          style={Glyph.Style.parse("fg:blue")}
          value={read((target) => bind(target, "scroll-y"))}
          onNotifyValue={(self) => {
            const target = props.target.peek()
            if (target) target.scrollY = self.value
          }}
        />
      </Glyph.Track>
    </Glyph.Slider>
  )
}
