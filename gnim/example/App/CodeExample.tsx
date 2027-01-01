import Gio from "gi://Gio?version=2.0"
import Glyph from "gi://Glyph?version=0.1"
import GlyphCode from "gi://GlyphCode?version=0.1"
import { createState, onCleanup } from "gnim"
import { fetchLanguage } from "./language"

export function CodeExample() {
  const [language, setLanguage] = createState<GlyphCode.Language | null>(null)
  const [status, setStatus] = createState("fetching the grammar")
  const cancellable = new Gio.Cancellable()

  fetchLanguage("js", cancellable)
    .then((language) => {
      setLanguage(language)
      setStatus("")
    })
    .catch((error) => setStatus(error.message))

  const snippet = [
    "// greets everyone on the list",
    "function greet(names) {",
    "  for (const name of names) {",
    "    console.log(`hello ${name}!`)",
    "  }",
    "  return names.length > 0",
    "}",
  ]

  onCleanup(() => cancellable.cancel())

  return (
    <Glyph.Box hexpand spacing={2}>
      <GlyphCode.Code language={language} content={snippet.join("\n")} />
      <Glyph.Text wrap hexpand style={Glyph.Style.parse("fg:bright-black")}>
        {status}
      </Glyph.Text>
    </Glyph.Box>
  )
}
