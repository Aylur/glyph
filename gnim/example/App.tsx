import Gio from "gi://Gio?version=2.0"
import GLib from "gi://GLib?version=2.0"
import Glyph from "gi://Glyph?version=0.1"
import GlyphCode from "gi://GlyphCode?version=0.1"
import GObject from "gi://GObject?version=2.0"
import { createListItemFactory } from "glyph/gnim"
import {
  type Accessor,
  bind,
  computed,
  createState,
  type GnimNode,
  onCleanup,
  onMount,
} from "gnim"
import { register } from "gnim/gobject"

const blue = Glyph.PaletteColor.ansi(Glyph.AnsiColor.BLUE)
const green = Glyph.PaletteColor.ansi(Glyph.AnsiColor.GREEN)
const gray = Glyph.PaletteColor.ansi(Glyph.AnsiColor.BRIGHT_BLACK)

function border(active: Accessor<boolean>) {
  return computed(() =>
    Glyph.Border.rounded(
      new Glyph.Style({ fg: active() ? blue : gray }),
      Glyph.Sides.ALL,
    ),
  )
}

function Row(props: { name: string; children: GnimNode }) {
  return (
    <Glyph.Box spacing={2}>
      <Glyph.Text
        widthRequest={9}
        valign={Glyph.Align.CENTER}
        style={new Glyph.Style({ fg: gray })}
      >
        {props.name}
      </Glyph.Text>
      {props.children}
    </Glyph.Box>
  )
}

function TextExample() {
  return (
    <Glyph.Text wrap hexpand>
      {"Text wraps and is made of spans, which can be "}
      <Glyph.Span
        style={new Glyph.Style({ attributes: Glyph.Attributes.BOLD })}
      >
        bold
      </Glyph.Span>
      {", "}
      <Glyph.Span style={new Glyph.Style({ fg: blue })}>colored</Glyph.Span>
      {" or "}
      <Glyph.Span
        link="https://example.com"
        style={new Glyph.Style({ underline: Glyph.Underline.SINGLE })}
      >
        a link
      </Glyph.Span>
    </Glyph.Text>
  )
}

function InputExample() {
  const [focused, setFocused] = createState(false)
  const [submitted, setSubmitted] = createState("press enter to submit")

  return (
    <Glyph.Box spacing={2} hexpand>
      <Glyph.Input
        text="edit me"
        widthRequest={20}
        border={border(focused)}
        onNotifyHasFocus={(self) => setFocused(self.hasFocus)}
        onActivate={(self) => {
          setSubmitted(`submitted "${self.text}"`)
          self.text = ""
        }}
      />
      <Glyph.Text valign={Glyph.Align.CENTER}>{submitted}</Glyph.Text>
    </Glyph.Box>
  )
}

function StyleExample() {
  const initial = "bold underline:curly fg:gradient(0, blue, #ff388b)"
  const [focused, setFocused] = createState(false)
  const [style, setStyle] = createState(Glyph.Style.parse(initial))
  const [status, setStatus] = createState("edit the style")

  function onEdit(text: string) {
    try {
      const style = Glyph.Style.parse(text)
      setStyle(style)
      setStatus(style.to_string() || "no style")
    } catch (error) {
      setStatus((error as Error).message)
    }
  }

  return (
    <Glyph.Box hexpand orientation={Glyph.Orientation.VERTICAL}>
      <Glyph.Input
        text={initial}
        border={border(focused)}
        onNotifyHasFocus={(self) => setFocused(self.hasFocus)}
        onNotifyText={(self) => onEdit(self.text)}
      />
      <Glyph.Text halign={Glyph.Align.START} style={style}>
        the quick brown fox jumps over the lazy dog
      </Glyph.Text>
      <Glyph.Text wrap style={Glyph.Style.parse("fg:bright-black")}>
        {status}
      </Glyph.Text>
    </Glyph.Box>
  )
}

const pinkToGreen = Glyph.GradientColor.new(
  [
    Glyph.RgbColor.hex(0xff388b),
    Glyph.RgbColor.hex(0x6b50ff),
    Glyph.RgbColor.hex(0x12c78f),
  ],
  -45,
)

function TextViewExample() {
  const [focused, setFocused] = createState(false)

  return (
    <Glyph.Clamp hexpand maximumSize={50} halign={Glyph.Align.START}>
      <Glyph.Clamp orientation={Glyph.Orientation.VERTICAL} maximumSize={6}>
        <Glyph.TextView
          wrap
          text={
            "several lines of text,\nwhich wrap when they are too long to fit"
          }
          border={border(focused)}
          onNotifyHasFocus={(self) => setFocused(self.hasFocus)}
        />
      </Glyph.Clamp>
    </Glyph.Clamp>
  )
}

function fetchLanguage(
  url: string,
  revision: string,
  cancellable: Gio.Cancellable,
) {
  return new Promise<GlyphCode.Language>((resolve, reject) => {
    GlyphCode.Language.fetch(
      url,
      revision,
      null,
      null,
      cancellable,
      (_, result) => {
        try {
          resolve(GlyphCode.Language.fetch_finish(result))
        } catch (error) {
          reject(error)
        }
      },
    )
  })
}

function CodeExample() {
  const [language, setLanguage] = createState<GlyphCode.Language | null>(null)
  const [status, setStatus] = createState("fetching the grammar")
  const cancellable = new Gio.Cancellable()

  fetchLanguage(
    "https://github.com/tree-sitter/tree-sitter-javascript",
    "58404d8cf191d69f2674a8fd507bd5776f46cb11",
    cancellable,
  )
    .then((language) => {
      setLanguage(language)
      setStatus("")
    })
    .catch((error) => setStatus(error.message))

  onCleanup(() => cancellable.cancel())

  const snippet = [
    "// greets everyone on the list",
    "function greet(names) {",
    "  for (const name of names) {",
    "    console.log(`hello ${name}!`)",
    "  }",
    "  return names.length > 0",
    "}",
  ]

  return (
    <Glyph.Box hexpand spacing={2}>
      <GlyphCode.Code language={language} content={snippet.join("\n")} />
      <Glyph.Text wrap hexpand style={new Glyph.Style({ fg: gray })}>
        {status}
      </Glyph.Text>
    </Glyph.Box>
  )
}

@register
class Entry extends GObject.Object {
  readonly name: string
  readonly group: string
  constructor(name: string, group: string) {
    super()
    this.name = name
    this.group = group
  }
}

function ListViewExample() {
  const [focused, setFocused] = createState(false)
  const [activated, setActivated] = createState("press enter to activate")
  const [list, setList] = createState<Glyph.ListView | null>(null)

  const groups = Gio.ListStore.new(Gio.ListModel)

  for (let group = 1; group <= 100; group++) {
    const store = Gio.ListStore.new(Entry)
    for (let i = 1; i <= 10; i++) {
      store.append(new Entry(`item ${group}.${i}`, `group ${group}`))
    }
    groups.append(store)
  }

  const model = new Glyph.SingleSelection({
    model: new Glyph.FlattenListModel({ model: groups }),
  })

  const headerFactory = createListItemFactory<Entry>((header) => (
    <Glyph.Text style={new Glyph.Style({ fg: gray })}>
      {header.as((header) => header?.item?.group ?? "")}
    </Glyph.Text>
  ))

  const factory = createListItemFactory<Entry>((row) => (
    <Glyph.Text
      style={computed(() => {
        const item = row()
        const selected = item && bind(item, "selected")()
        const active = item && bind(item, "focused")()
        return new Glyph.Style({
          fg: selected ? blue : null,
          attributes: active ? Glyph.Attributes.REVERSE : Glyph.Attributes.NONE,
        })
      })}
    >
      {row.as((row) => row?.item?.name ?? "")}
    </Glyph.Text>
  ))

  return (
    <Glyph.Box spacing={2} hexpand>
      {/* the list decides the height, not the scrollbar */}
      <Glyph.Overlay valign={Glyph.Align.START} border={border(focused)}>
        <Glyph.ListView
          ref={(self) => setList(self)}
          widthRequest={20}
          padding={new Glyph.Edges({ right: 1 })}
          maxContentHeight={7}
          model={model}
          factory={factory}
          headerFactory={headerFactory}
          onNotifyHasFocus={(self) => setFocused(self.hasFocus)}
          onActivate={(_, position) => {
            const item = model.get_item(position) as Entry
            setActivated(`activated "${item.name}"`)
          }}
        />
        <Scrollbar target={list} halign={Glyph.Align.END} />
      </Glyph.Overlay>
      <Glyph.Text valign={Glyph.Align.CENTER}>{activated}</Glyph.Text>
    </Glyph.Box>
  )
}

function ButtonExample() {
  const [focused, setFocused] = createState(false)
  const [hovered, setHovered] = createState(false)
  const [count, setCount] = createState(0)

  const border = computed(() => {
    const style = new Glyph.Style({ fg: pinkToGreen })
    return focused() || hovered()
      ? Glyph.Border.heavy(style, Glyph.Sides.ALL)
      : Glyph.Border.rounded(style, Glyph.Sides.ALL)
  })

  return (
    <Glyph.Button
      padding={Glyph.Edges.symmetric(1, 0)}
      border={border}
      onNotifyHasFocus={(self) => setFocused(self.hasFocus)}
      onNotifyHovered={(self) => setHovered(self.hovered)}
      onClicked={() => setCount((count) => count + 1)}
    >
      <Glyph.Text>{count.as((count) => `clicked ${count} times`)}</Glyph.Text>
    </Glyph.Button>
  )
}

function BoxExample() {
  return (
    <Glyph.Box
      spacing={1}
      homogeneous
      padding={Glyph.Edges.symmetric(1, 0)}
      border={Glyph.Border.single(
        new Glyph.Style({ fg: gray }),
        Glyph.Sides.LEFT | Glyph.Sides.RIGHT,
      )}
    >
      <Glyph.Text>one</Glyph.Text>
      <Glyph.Text>two</Glyph.Text>
      <Glyph.Text>three</Glyph.Text>
    </Glyph.Box>
  )
}

function PatternExample() {
  const style = new Glyph.Style({ fg: gray })

  return (
    <Glyph.Box
      padding={Glyph.Edges.symmetric(1, 0)}
      border={
        new Glyph.Border({
          style,
          top: "-_",
          bottom: "_-",
          left: "│┆",
          right: "┆│",
          topLeft: "+",
          topRight: "+",
          bottomLeft: "+",
          bottomRight: "+",
        })
      }
    >
      <Glyph.Text>{"borders can repeat\nmore than one\ncharacter"}</Glyph.Text>
    </Glyph.Box>
  )
}

function TableExample() {
  const header = ["Planet", "Radius", "Known for", "Day"]
  const rows = [
    header,
    ["Earth", "371 km", "life", "24.0 h"],
    ["Mars", "3390 km", "the tallest volcano", "24.7 h"],
  ]

  const isNumeric = (column: number) => column === 1 || column === 3

  const highlight = new Glyph.Border({
    style: new Glyph.Style({ fg: blue }),
    top: "━",
    bottom: "━",
    left: "┃",
    right: "┃",
    topLeft: "╆",
    topRight: "╅",
    bottomLeft: "╄",
    bottomRight: "╃",
  })

  return (
    <Glyph.Grid
      innerLines={Glyph.GridLines.COLUMNS | Glyph.GridLines.HEADER}
      lines={Glyph.Border.single(
        new Glyph.Style({ fg: gray }),
        Glyph.Sides.TOP | Glyph.Sides.BOTTOM,
      )}
    >
      {rows.flatMap((cells, row) =>
        cells.map((text, column) => (
          <Glyph.GridLayoutChild row={row} column={column}>
            <Glyph.Box
              padding={Glyph.Edges.symmetric(1, 0)}
              border={row === 1 && column === 1 ? highlight : null}
            >
              <Glyph.Text
                halign={
                  row > 0 && isNumeric(column)
                    ? Glyph.Align.END
                    : Glyph.Align.START
                }
                style={
                  row === 0
                    ? new Glyph.Style({ attributes: Glyph.Attributes.BOLD })
                    : null
                }
              >
                {text}
              </Glyph.Text>
            </Glyph.Box>
          </Glyph.GridLayoutChild>
        )),
      )}
    </Glyph.Grid>
  )
}

function MeterExample() {
  const c1 = Glyph.RgbColor.hex(0x40a02b)
  const c2 = Glyph.RgbColor.hex(0xd20f39)

  const [value, setValue] = createState(0)
  const label = computed(() => `${Math.round(value() * 100)}%`)

  const timeout = setInterval(() => setValue((v) => (v + 0.01) % 1), 100)
  onCleanup(() => clearInterval(timeout))

  return (
    <Glyph.Box orientation={Glyph.Orientation.VERTICAL}>
      <Glyph.Meter value={value} widthRequest={40}>
        <Glyph.Track style={new Glyph.Style({ bg: gray })}>
          <Glyph.Fill
            onStyleCell={(_, cell, length) =>
              new Glyph.Style({
                fg: Glyph.MixColor.new(c1, c2, cell / (length - 1)),
              })
            }
          />
          <Glyph.Text halign={Glyph.Align.CENTER}>{label}</Glyph.Text>
        </Glyph.Track>
      </Glyph.Meter>
      <Glyph.Meter value={value} widthRequest={40}>
        <Glyph.Track grapheme="─" style={new Glyph.Style({ fg: gray })}>
          <Glyph.Fill
            grapheme="🬋"
            onStyleCell={(_, cell, length) =>
              new Glyph.Style({
                fg: Glyph.MixColor.new(c2, c1, cell / (length - 1)),
              })
            }
          />
          <Glyph.Text halign={Glyph.Align.CENTER}>{label}</Glyph.Text>
        </Glyph.Track>
      </Glyph.Meter>
    </Glyph.Box>
  )
}

function SliderExample() {
  const [lower, setLower] = createState(0.2)
  const [upper, setUpper] = createState(0.4)
  const [lowerActive, setLowerActive] = createState(false)
  const [upperActive, setUpperActive] = createState(false)

  return (
    <Glyph.Slider widthRequest={40}>
      <Glyph.Box spacing={1}>
        <Glyph.Track grapheme="─" style={new Glyph.Style({ fg: gray })}>
          <Glyph.Fill grapheme="─" style={new Glyph.Style({ fg: blue })} />
          <Glyph.Thumb
            value={lower}
            onNotifyValue={(self) => setLower(self.value)}
            style={lowerActive.as((active) =>
              active ? new Glyph.Style({ fg: blue }) : null,
            )}
            onNotifyHasFocus={(self) => setLowerActive(self.hasFocus)}
          />
          <Glyph.Thumb
            value={upper}
            onNotifyValue={(self) => setUpper(self.value)}
            style={upperActive.as((active) =>
              active ? new Glyph.Style({ fg: blue }) : null,
            )}
            onNotifyHasFocus={(self) => setUpperActive(self.hasFocus)}
          />
        </Glyph.Track>
        <Glyph.Text>
          {lower.as((v) => v.toFixed(2))}
          {" - "}
          {upper.as((v) => v.toFixed(2))}
        </Glyph.Text>
      </Glyph.Box>
    </Glyph.Slider>
  )
}

// a sphere, with transparent pixels around it
function sphere(size: number) {
  const pixels = new Uint8Array(size * size * 4)
  for (let y = 0; y < size; y++) {
    for (let x = 0; x < size; x++) {
      const dx = (2 * x) / size - 1
      const dy = (2 * y) / size - 1
      const distance = Math.hypot(dx, dy)
      const light = Math.max(0, 1 - Math.hypot(dx + 0.4, dy + 0.4) / 1.5)
      pixels.set(
        [60 + 195 * light, 90 * light, 255 * light, distance < 1 ? 255 : 0],
        (y * size + x) * 4,
      )
    }
  }
  return Glyph.Texture.new(new GLib.Bytes(pixels), size, size, 0)
}

function ImageExample() {
  return <Glyph.Image texture={sphere(160)} widthRequest={16} />
}

function DrawExample() {
  const shadow = { x: 3, y: 1 }
  const pattern = Glyph.Style.parse("fg:mix(bg,fg,0.5)")
  const dimmed = Glyph.Style.parse("fg:mix(bg,fg,0.24)")

  function drawPattern(canvas: Glyph.Canvas) {
    const width = canvas.width - shadow.x
    const height = canvas.height - shadow.y
    canvas.fill(shadow.x, shadow.y, width, height, "/", dimmed)
    canvas.fill(0, 0, width, height, "/", pattern)
  }

  // later cards are drawn on top
  const cards = [
    { name: "Bitter Melon", x: 22, y: 1 },
    { name: "Sriracha", x: 11, y: 7 },
    { name: "Pickles", x: 4, y: 2 },
  ]

  return (
    <Glyph.Box
      layoutManager={new Glyph.FixedLayout()}
      widthRequest={48}
      heightRequest={15}
      onDraw={(_, canvas) => drawPattern(canvas)}
    >
      {cards.map(({ name, x, y }) => (
        <Glyph.FixedLayoutChild x={x} y={y}>
          <Glyph.Box
            widthRequest={16}
            heightRequest={5}
            border={Glyph.Border.rounded(
              new Glyph.Style({ fg: pinkToGreen }),
              Glyph.Sides.ALL,
            )}
            onDraw={(_, canvas) =>
              canvas.fill(0, 0, canvas.width, canvas.height, " ", null)
            }
          >
            <Glyph.Text
              hexpand
              halign={Glyph.Align.CENTER}
              valign={Glyph.Align.CENTER}
            >
              {name}
            </Glyph.Text>
          </Glyph.Box>
        </Glyph.FixedLayoutChild>
      ))}
    </Glyph.Box>
  )
}

function AnimationExample(props: { terminal: Glyph.Terminal }) {
  const width = 40
  const bg = bind(props.terminal, "background-color")

  const animation = new Glyph.TimedAnimation({
    clock: props.terminal.frameClock,
    valueFrom: 0,
    valueTo: width - 1,
    duration: 1000,
    easing: Glyph.CubicBezier.new(0.65, 0, 0.35, 1),
  })
  const column = bind(animation, "value").as(Math.round)

  animation.connect("done", () => {
    const { valueFrom, valueTo } = animation
    animation.valueFrom = valueTo
    animation.valueTo = valueFrom
    animation.play()
  })

  onMount(() => animation.play())
  onCleanup(() => animation.reset())

  return (
    <Glyph.Overlay>
      <Glyph.Separator
        grapheme=" "
        widthRequest={width}
        style={
          new Glyph.Style({ bg: Glyph.GradientColor.new([blue, green], 0) })
        }
      />
      <Glyph.Text
        halign={Glyph.Align.START}
        margin={column.as((x) => Glyph.Edges.new(0, 0, 0, x))}
        style={bg.as((fg) => new Glyph.Style({ fg }))}
      >
        ●{" "}
      </Glyph.Text>
    </Glyph.Overlay>
  )
}

function Scrollbar(props: {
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
        style={new Glyph.Style({ fg: gray })}
      >
        <Glyph.Thumb
          focusable={false}
          grapheme="🮉"
          style={new Glyph.Style({ fg: blue })}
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

export default function App(app: Glyph.Application) {
  const [viewport, setViewport] = createState<Glyph.Viewport | null>(null)

  function onKey(event: Glyph.KeyEvent) {
    switch (event.to_string()) {
      case "q":
      case "ctrl+c":
        app.quit()
        return true
      default:
        return false
    }
  }

  return (
    <Glyph.Window
      application={app}
      ref={(self) => self.present()}
      onNotifyFocusWidget={({ focusWidget }) => {
        if (focusWidget) viewport.peek()?.scroll_to(focusWidget)
      }}
    >
      <Glyph.KeyController onKeyPressed={(_, event) => onKey(event)} />
      <Glyph.Box
        vexpand
        orientation={Glyph.Orientation.VERTICAL}
        border={Glyph.Border.rounded(null, Glyph.Sides.ALL)}
      >
        <Glyph.Box vexpand>
          <Glyph.Viewport hexpand ref={(self) => setViewport(self)}>
            <Glyph.Box
              orientation={Glyph.Orientation.VERTICAL}
              padding={Glyph.Edges.symmetric(2, 1)}
              spacing={1}
            >
              <Row name="Text">
                <TextExample />
              </Row>
              <Row name="Style">
                <StyleExample />
              </Row>
              <Row name="Input">
                <InputExample />
              </Row>
              <Row name="TextView">
                <TextViewExample />
              </Row>
              <Row name="Code">
                <CodeExample />
              </Row>
              <Row name="ListView">
                <ListViewExample />
              </Row>
              <Row name="Button">
                <ButtonExample />
              </Row>
              <Row name="Box">
                <BoxExample />
              </Row>
              <Row name="Pattern">
                <PatternExample />
              </Row>
              <Row name="Table">
                <TableExample />
              </Row>
              <Row name="Spinner">
                <Glyph.Spinner style={new Glyph.Style({ fg: blue })} />
              </Row>
              <Row name="Image">
                <ImageExample />
              </Row>
              <Row name="Draw">
                <DrawExample />
              </Row>
              <Row name="Slider">
                <SliderExample />
              </Row>
              <Row name="Meter">
                <MeterExample />
              </Row>
              <Row name="Animation">
                <AnimationExample terminal={app.terminal} />
              </Row>
              <Row name="Separator">
                <Glyph.Separator
                  widthRequest={40}
                  style={new Glyph.Style({ fg: gray })}
                />
              </Row>
            </Glyph.Box>
          </Glyph.Viewport>
          <Scrollbar target={viewport} />
        </Glyph.Box>
        <Glyph.Text style={new Glyph.Style({ fg: gray })}>
          tab move focus · q or ctrl+c quit
        </Glyph.Text>
      </Glyph.Box>
    </Glyph.Window>
  )
}
