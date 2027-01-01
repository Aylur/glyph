import Glyph from "gi://Glyph?version=0.1"
import { createState, type GnimNode } from "gnim"
import { app, t } from "../app"
import { AnimationExample } from "./AnimationExample"
import { BoxExample } from "./BoxExample"
import { ButtonExample } from "./ButtonExample"
import { CodeExample } from "./CodeExample"
import { DrawExample } from "./DrawExample"
import { ImageExample } from "./ImageExample"
import { InputExample } from "./InputExample"
import { ListViewExample } from "./ListViewExample"
import { MarkdownExample } from "./MarkdownExample"
import { MeterExample } from "./MeterExample"
import { Scrollbar } from "./Scrollbar"
import { SliderExample } from "./SliderExample"
import { SpinnerExample } from "./SpinnerExample"
import { StyleExample } from "./StyleExample"
import { TableExample } from "./TableExample"
import { TextExample } from "./TextExample"
import { TextViewExample } from "./TextViewExample"

const green = Glyph.PaletteColor.ansi(Glyph.AnsiColor.GREEN)
const black = Glyph.PaletteColor.ansi(Glyph.AnsiColor.BLACK)
const gray = Glyph.PaletteColor.ansi(Glyph.AnsiColor.BRIGHT_BLACK)

function Row(props: { name: string; children: GnimNode }) {
  return (
    <Glyph.Box spacing={1} orientation={Glyph.Orientation.VERTICAL}>
      <Glyph.Text
        widthRequest={9}
        valign={Glyph.Align.CENTER}
        style=<Glyph.Style
          bg={green}
          fg={black}
          attributes={Glyph.Attributes.BOLD}
        />
      >
        {` ${props.name} `}
      </Glyph.Text>
      {props.children}
    </Glyph.Box>
  )
}

export default function App() {
  const [viewport, setViewport] = createState<Glyph.Viewport | null>(null)
  const [width, setWidth] = createState(80)
  const [height, setHeight] = createState(80)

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
      onNotifyWidth={({ width }) => setWidth(width)}
      onNotifyHeight={({ height }) => setHeight(height)}
      onNotifyFocusWidget={({ focusWidget }) => {
        if (focusWidget) viewport()?.scroll_to(focusWidget)
      }}
    >
      <Glyph.KeyController onKeyPressed={(_, event) => onKey(event)} />
      <Glyph.Box vexpand orientation={Glyph.Orientation.VERTICAL}>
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
              <Row name="Box">
                <BoxExample />
              </Row>
              <Row name="Button">
                <ButtonExample />
              </Row>
              <Row name="Input">
                <InputExample />
              </Row>
              <Row name="ListView">
                <ListViewExample />
              </Row>
              <Row name="TextView">
                <TextViewExample />
              </Row>
              <Row name="Table">
                <TableExample />
              </Row>
              <Row name="Spinner">
                <SpinnerExample />
              </Row>
              <Row name="Slider">
                <SliderExample />
              </Row>
              <Row name="Meter">
                <MeterExample />
              </Row>
              <Row name="Code">
                <CodeExample />
              </Row>
              <Row name="Image">
                <ImageExample />
              </Row>
              <Row name="Draw">
                <DrawExample />
              </Row>
              <Row name="Animation">
                <AnimationExample terminal={app.terminal} />
              </Row>
              <Row name="Markdown">
                <MarkdownExample />
              </Row>
            </Glyph.Box>
          </Glyph.Viewport>
          <Scrollbar target={viewport} />
        </Glyph.Box>
        <Glyph.Box margin=<Glyph.Edges top={1} left={1} right={1} />>
          <Glyph.Text style=<Glyph.Style fg={gray} />>
            {t("tab move focus · q or ctrl+c quit")}
          </Glyph.Text>
          <Glyph.Text hexpand halign={Glyph.Align.END}>
            {width}:{height}
          </Glyph.Text>
        </Glyph.Box>
      </Glyph.Box>
    </Glyph.Window>
  )
}
