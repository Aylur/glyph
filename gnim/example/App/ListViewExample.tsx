import { createListItemFactory } from "@gnim-js/glyph"
import Gio from "gi://Gio?version=2.0"
import Glyph from "gi://Glyph?version=0.1"
import GObject from "gi://GObject?version=2.0"
import { bind, computed, createState } from "gnim"
import { register } from "gnim/gobject"
import { Scrollbar } from "./Scrollbar"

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

export function ListViewExample() {
  const [focused, setFocused] = createState(false)
  const [activated, setActivated] = createState("press enter to activate")
  const [list, setList] = createState<Glyph.ListView | null>(null)

  const border = computed(() =>
    Glyph.Border.rounded(
      Glyph.Style.parse(focused() ? "fg:blue" : "fg:bright-black"),
      Glyph.Sides.ALL,
    ),
  )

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

  return (
    <Glyph.Box orientation={Glyph.Orientation.VERTICAL} hexpand>
      {/* the list decides the height, not the scrollbar */}
      <Glyph.Overlay halign={Glyph.Align.START} border={border}>
        <Glyph.ListView
          ref={(self) => setList(self)}
          widthRequest={20}
          padding={new Glyph.Edges({ right: 1 })}
          maxContentHeight={7}
          model={model}
          onNotifyHasFocus={(self) => setFocused(self.hasFocus)}
          onActivate={(_, position) => {
            const item = model.get_item(position) as Entry
            setActivated(`activated "${item.name}"`)
          }}
          headerFactory={createListItemFactory<Entry>((header) => (
            <Glyph.Text style={Glyph.Style.parse("fg:bright-black")}>
              {header.as((header) => header?.item?.group ?? "")}
            </Glyph.Text>
          ))}
          factory={createListItemFactory<Entry>((row) => (
            <Glyph.Text
              style={computed(() => {
                const item = row()
                const selected = item && bind(item, "selected")()
                const active = item && bind(item, "focused")()
                return new Glyph.Style({
                  fg: selected
                    ? Glyph.PaletteColor.ansi(Glyph.AnsiColor.BLUE)
                    : null,
                  attributes: active
                    ? Glyph.Attributes.REVERSE
                    : Glyph.Attributes.NONE,
                })
              })}
            >
              {row.as((row) => row?.item?.name ?? "")}
            </Glyph.Text>
          ))}
        />
        <Scrollbar target={list} halign={Glyph.Align.END} />
      </Glyph.Overlay>
      <Glyph.Text valign={Glyph.Align.CENTER}>{activated}</Glyph.Text>
    </Glyph.Box>
  )
}
