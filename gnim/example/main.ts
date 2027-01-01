import { GlyphRenderer } from "@gnim-js/glyph"
import { render } from "gnim"
import App from "./App"
import { app } from "./app"

app.connect("activate", () => {
  const dispose = render(new GlyphRenderer(), App)
  app.connect("shutdown", dispose)
})

await app.runAsync(null)
