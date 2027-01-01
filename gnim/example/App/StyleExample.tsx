import Glyph from "gi://Glyph?version=0.1"
import { computed, createState } from "gnim"
import { t } from "../app"

export function StyleExample() {
  const initial = "bold underline:curly fg:gradient(0, blue, #ff388b)"
  const [focused, setFocused] = createState(false)
  const [style, setStyle] = createState(Glyph.Style.parse(initial))
  const [status, setStatus] = createState("")

  const border = computed(() =>
    Glyph.Border.rounded(
      Glyph.Style.parse(focused() ? "fg:blue" : "fg:bright-black"),
      Glyph.Sides.ALL,
    ),
  )

  function onEdit(text: string) {
    try {
      const style = Glyph.Style.parse(text)
      setStyle(style)
      setStatus("")
    } catch (error) {
      setStatus((error as Error).message)
    }
  }

  return (
    <Glyph.Box hexpand orientation={Glyph.Orientation.VERTICAL}>
      <Glyph.Input
        text={initial}
        border={border}
        onNotifyHasFocus={(self) => setFocused(self.hasFocus)}
        onNotifyText={(self) => onEdit(self.text)}
      />
      <Glyph.Text halign={Glyph.Align.START} style={style}>
        {t("the quick brown fox jumps over the lazy dog")}
      </Glyph.Text>
      <Glyph.Text wrap style={Glyph.Style.parse("fg:red")}>
        {status}
      </Glyph.Text>
    </Glyph.Box>
  )
}
