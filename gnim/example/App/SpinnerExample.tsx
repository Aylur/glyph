import Glyph from "gi://Glyph?version=0.1"

const green = Glyph.PaletteColor.ansi(Glyph.AnsiColor.GREEN)
const red = Glyph.PaletteColor.ansi(Glyph.AnsiColor.RED)
const blue = Glyph.PaletteColor.ansi(Glyph.AnsiColor.BLUE)

export function SpinnerExample() {
  const bars = [..."▁▂▃▄▅▆▇█▇▆▅▄▃▂"]

  const peak = bars.length / 2

  function frameStyle(step: number) {
    const distance = Math.abs((step % bars.length) - peak) / peak
    return new Glyph.Style({ fg: Glyph.MixColor.new(red, green, distance) })
  }

  return (
    <Glyph.Box orientation={Glyph.Orientation.VERTICAL}>
      <Glyph.Box spacing={5}>
        <Glyph.Spinner style=<Glyph.Style fg={blue} /> />
        <Glyph.Text>default</Glyph.Text>
      </Glyph.Box>
      <Glyph.Box spacing={5}>
        <Glyph.Spinner
          construct={Glyph.Spinner.arc}
          style=<Glyph.Style fg={blue} />
        />
        <Glyph.Text>arc</Glyph.Text>
      </Glyph.Box>
      <Glyph.Box spacing={5}>
        <Glyph.Spinner
          construct={Glyph.Spinner.line}
          style=<Glyph.Style fg={blue} />
        />
        <Glyph.Text>line</Glyph.Text>
      </Glyph.Box>
      <Glyph.Box spacing={1}>
        <Glyph.Spinner
          frames={["[   ]", "[🬋  ]", "[🬋🬋 ]", "[🬋🬋🬋]", "[ 🬋🬋]", "[  🬋]"]}
          interval={150}
          style=<Glyph.Style fg={blue} />
        />
        <Glyph.Text>custom</Glyph.Text>
      </Glyph.Box>
      <Glyph.Box spacing={5}>
        <Glyph.Spinner
          frames={bars}
          interval={100}
          style={frameStyle(0)}
          onFrame={(self, step) => {
            self.style = frameStyle(step)
          }}
        />
        <Glyph.Text>styled frames</Glyph.Text>
      </Glyph.Box>
    </Glyph.Box>
  )
}
