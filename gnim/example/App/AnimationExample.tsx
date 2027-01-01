import Glyph from "gi://Glyph?version=0.1"
import { onCleanup, onMount } from "gnim"

type Rocket = {
  x: number
  color: Glyph.Color
  rise: Glyph.TimedAnimation
  burst: Glyph.TimedAnimation
  sparks: Array<{ dx: number; dy: number }>
}

const width = 45
const height = 12
const colors = [
  Glyph.AnsiColor.RED,
  Glyph.AnsiColor.GREEN,
  Glyph.AnsiColor.YELLOW,
  Glyph.AnsiColor.BLUE,
  Glyph.AnsiColor.MAGENTA,
  Glyph.AnsiColor.CYAN,
].map((color) => Glyph.PaletteColor.ansi(color))

export function AnimationExample(props: { terminal: Glyph.Terminal }) {
  let widget: Glyph.Widget | null = null
  let timeout: ReturnType<typeof setTimeout> | null = null

  const clock = props.terminal.frameClock
  const background = Glyph.DefaultColor.background()
  const rockets = new Set<Rocket>()

  function launch(x: number, y: number) {
    const rise = new Glyph.TimedAnimation({
      clock,
      valueFrom: height - 1,
      valueTo: y,
      duration: 300 + (height - y) * 40,
    })
    const burst = new Glyph.TimedAnimation({
      clock,
      valueFrom: 0,
      valueTo: 1,
      duration: 1400,
    })
    const rocket: Rocket = {
      x,
      color: colors[Math.floor(Math.random() * colors.length)]!,
      rise,
      burst,
      sparks: Array.from({ length: 28 }, () => {
        const angle = Math.random() * 2 * Math.PI
        const speed = 1 + Math.random() * 3
        // cells are about twice as tall as they are wide
        return { dx: 2 * speed * Math.cos(angle), dy: speed * Math.sin(angle) }
      }),
    }

    rise.connect("notify::value", () => widget?.queue_draw())
    rise.connect("done", () => burst.play())
    burst.connect("notify::value", () => widget?.queue_draw())
    burst.connect("done", () => {
      rockets.delete(rocket)
      widget?.queue_draw()
    })

    rockets.add(rocket)
    rise.play()
  }

  function launchRandomly() {
    launch(
      5 + Math.floor(Math.random() * (width - 10)),
      2 + Math.floor(Math.random() * (height / 2)),
    )
    timeout = setTimeout(launchRandomly, 300 + Math.random() * 1200)
  }

  function draw(canvas: Glyph.Canvas) {
    for (const { x, color, rise, burst, sparks } of rockets) {
      if (burst.state === Glyph.AnimationState.IDLE) {
        canvas.print(
          x,
          Math.round(rise.value),
          "│",
          new Glyph.Style({ fg: color }),
        )
        continue
      }

      const time = burst.value
      const fg = Glyph.MixColor.new(color, background, time)
      const style = new Glyph.Style({ fg })
      const grapheme = time < 0.4 ? "✦" : time < 0.8 ? "•" : "·"
      for (const { dx, dy } of sparks) {
        const gravity = 2 * time * time
        canvas.print(
          Math.round(x + dx * time),
          Math.round(rise.value + dy * time + gravity),
          grapheme,
          style,
        )
      }
    }
  }

  onMount(launchRandomly)
  onCleanup(() => {
    if (timeout) clearTimeout(timeout)
    for (const { rise, burst } of rockets) {
      rise.reset()
      burst.reset()
    }
  })

  return (
    <Glyph.Widget
      ref={(self) => (widget = self)}
      halign={Glyph.Align.START}
      border={Glyph.Border.rounded(
        Glyph.Style.parse("fg:bright-black"),
        Glyph.Sides.ALL,
      )}
      widthRequest={width + 2}
      heightRequest={height + 2}
      onDraw={(_, canvas) => draw(canvas)}
    />
  )
}
