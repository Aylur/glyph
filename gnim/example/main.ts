import Gio from "gi://Gio?version=2.0"
import Glyph from "gi://Glyph?version=0.1"
import { render } from "gnim"
import App from "./App"
import { GlyphRenderer } from "glyph/gnim"

const app = Glyph.Application.new(
  "test.cli.app",
  Gio.ApplicationFlags.DEFAULT_FLAGS,
)

app.connect("activate", () => {
  const dispose = render(new GlyphRenderer(), () => App(app))
  app.connect("shutdown", dispose)
})

await app.runAsync(null)
