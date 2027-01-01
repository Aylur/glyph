import Gio from "gi://Gio?version=2.0"
import Glyph from "gi://Glyph?version=0.1"
import { createDomain } from "gnim/intl"

export const { gettext: t } = createDomain("test.tui.app")

export const app = Glyph.Application.new(
  "test.tui.app",
  Gio.ApplicationFlags.DEFAULT_FLAGS,
)
