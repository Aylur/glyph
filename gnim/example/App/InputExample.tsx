import Glyph from "gi://Glyph?version=0.1"
import { computed, createState } from "gnim"

export function InputExample() {
  const [focused, setFocused] = createState(false)
  const [submitted, setSubmitted] = createState("press enter to submit")

  const border = computed(() =>
    Glyph.Border.rounded(
      Glyph.Style.parse(focused() ? "fg:blue" : "fg:bright-black"),
      Glyph.Sides.ALL,
    ),
  )

  return (
    <Glyph.Clamp maximumSize={80} halign={Glyph.Align.START}>
      <Glyph.Box orientation={Glyph.Orientation.VERTICAL}>
        <Glyph.Input
          text="edit me"
          halign={Glyph.Align.START}
          widthRequest={40}
          border={border}
          onNotifyHasFocus={(self) => setFocused(self.hasFocus)}
          onActivate={(self) => {
            setSubmitted(`submitted "${self.text}"`)
            self.text = ""
          }}
        />
        <Glyph.Text wrap>{submitted}</Glyph.Text>
      </Glyph.Box>
    </Glyph.Clamp>
  )
}
