import Glyph from "gi://Glyph?version=0.1"
import { computed, createState } from "gnim"
import { Scrollbar } from "./Scrollbar"

export function TextViewExample() {
  const [focused, setFocused] = createState(false)
  const [view, setView] = createState<Glyph.TextView | null>(null)

  const border = computed(
    () =>
      new Glyph.Border({
        sides: Glyph.Sides.LEFT | Glyph.Sides.TOP,
        style: Glyph.Style.parse(
          focused() ? "fg:gradient(90,green,blue,red) " : "fg:black",
        ),
        top: "▁",
        topLeft: "▁",
        left: "▍",
      }),
  )

  const textstyle = computed(() =>
    Glyph.Style.parse(focused() ? "bg:mix(bg,fg,0.05)" : ""),
  )

  const lorem = [
    "Lorem ipsum dolor sit amet, officia excepteur ex fugiat reprehenderit enim labore culpa sint ad nisi Lorem pariatur mollit ex esse exercitation amet",
    "Nisi anim cupidatat excepteur officia",
    "Reprehenderit nostrud nostrud ipsum Lorem est aliquip amet voluptate voluptate dolor minim nulla est proident",
    "Nostrud officia pariatur ut officia",
    "Sit irure elit esse ea nulla sunt ex occaecat reprehenderit commodo officia dolor Lorem duis laboris cupidatat officia voluptate",
    "Culpa proident adipisicing id nulla nisi laboris ex in Lorem sunt duis officia eiusmod",
    "Aliqua reprehenderit commodo ex non excepteur duis sunt velit enim",
    "Voluptate laboris sint cupidatat ullamco ut ea consectetur et est culpa et culpa duis",
  ]

  return (
    <Glyph.Clamp border={border} maximumSize={50} halign={Glyph.Align.START}>
      <Glyph.Clamp orientation={Glyph.Orientation.VERTICAL} maximumSize={6}>
        <Glyph.Overlay>
          <Glyph.TextView
            ref={setView}
            wrap
            style={textstyle}
            padding=<Glyph.Edges right={1} />
            text={lorem.join(". ")}
            onNotifyHasFocus={(self) => setFocused(self.hasFocus)}
          />
          <Scrollbar target={view} halign={Glyph.Align.END} />
        </Glyph.Overlay>
      </Glyph.Clamp>
    </Glyph.Clamp>
  )
}
