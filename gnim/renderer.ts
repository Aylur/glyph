import GObject from "gi://GObject?version=2.0"
import Glyph from "gi://Glyph?version=0.1"
import {
  type Accessor,
  BaseRenderer,
  type CC,
  type CCProps,
  createRoot,
  createState,
  getScope,
  type GnimNode,
  MissingMethodError,
  newObject,
  render,
} from "gnim"

type Props = Record<string, unknown>

export class GlyphRenderer extends BaseRenderer {
  private wrappers = new WeakMap<Glyph.Span, Glyph.Text>()
  private layoutWidgets = new WeakMap<Glyph.LayoutChild, Glyph.Widget>()
  private layoutHandlers = new WeakMap<Glyph.LayoutChild, number>()

  override constructObject(
    element: CC,
    props: Record<string, unknown>,
  ): GObject.Object {
    if (element.prototype instanceof Glyph.LayoutChild) {
      const { children, ...rest } = props
      const slot = `${element.name}:child`
      const object = this.newObject(element, rest as CCProps<GObject.Object>)
      const child = this.resolveChild(children as GnimNode, slot)
      const widget = this.wrap(object, child)
      if (!(widget instanceof Glyph.Widget)) {
        throw new MissingMethodError("appendChild", object, child)
      }

      this.layoutWidgets.set(object as Glyph.LayoutChild, widget)
      return object
    }

    return this.newObject(element, props as CCProps<GObject.Object>)
  }

  private attachLayoutChild(
    parent: Glyph.Container,
    layoutChild: Glyph.LayoutChild,
  ) {
    const widget = this.layoutWidgets.get(layoutChild)
    if (!widget)
      throw new MissingMethodError("appendChild", parent, layoutChild)

    const layoutClass = layoutChild.constructor as typeof GObject.Object
    const manager = parent.layoutManager
    if (!(manager?.get_layout_child(widget) instanceof layoutClass)) {
      const layout = manager?.constructor.name ?? "no layout manager"
      throw Error(
        `${layoutClass.name} cannot be used in ${parent.constructor.name} with ${layout}`,
      )
    }

    const names = GObject.Object.list_properties
      .call(layoutClass)
      .filter((spec) => spec.flags & GObject.ParamFlags.WRITABLE)
      .map((spec) => spec.name)

    const sync = (name: string) => {
      const target = manager.get_layout_child(widget) as unknown as Props
      target[name] = (layoutChild as unknown as Props)[name]
    }

    for (const name of names) sync(name)

    this.layoutHandlers.set(
      layoutChild,
      layoutChild.connect("notify", (_, spec: GObject.ParamSpec) => {
        if (names.includes(spec.name)) sync(spec.name)
      }),
    )
    parent.insert_child(widget, null)
  }

  private detachLayoutChild(
    parent: Glyph.Container,
    layoutChild: Glyph.LayoutChild,
  ) {
    const id = this.layoutHandlers.get(layoutChild)
    if (id) layoutChild.disconnect(id)
    this.layoutHandlers.delete(layoutChild)

    const widget = this.layoutWidgets.get(layoutChild)
    if (widget) parent.remove_child(widget)
  }

  override createText(text: string): GObject.Object {
    return new Glyph.Span({ content: text })
  }

  private wrap(parent: GObject.Object, child: GObject.Object) {
    if (!(child instanceof Glyph.Span) || parent instanceof Glyph.Text) {
      return child
    }

    let text = this.wrappers.get(child)
    if (!text) {
      text = new Glyph.Text()
      text.append(child)
      this.wrappers.set(child, text)
    }
    return text
  }

  override appendChild(parent: GObject.Object, child: GObject.Object) {
    if (
      child instanceof Glyph.EventController &&
      parent instanceof Glyph.EventTarget
    ) {
      parent.add_controller(child)
      return
    }

    if (parent instanceof Glyph.Span && child instanceof Glyph.Span) {
      parent.content = child.content
      return
    }

    if (parent instanceof Glyph.Text && child instanceof Glyph.Span) {
      parent.append(child)
      return
    }

    if (parent instanceof Glyph.ListItem) {
      parent.child = this.wrap(parent, child) as Glyph.Widget
      return
    }

    if (
      parent instanceof Glyph.Container &&
      child instanceof Glyph.LayoutChild
    ) {
      this.attachLayoutChild(parent, child)
      return
    }

    const widget = this.wrap(parent, child)
    if (!(
      parent instanceof Glyph.Container && widget instanceof Glyph.Widget
    )) {
      throw new MissingMethodError("appendChild", parent, child)
    }

    parent.insert_child(widget, null)
  }

  override removeChild(parent: GObject.Object, child: GObject.Object) {
    if (
      child instanceof Glyph.EventController &&
      parent instanceof Glyph.EventTarget
    ) {
      parent.remove_controller(child)
      return
    }

    // gnim removes the text instead of setting it to an empty string
    if (parent instanceof Glyph.Span && child instanceof Glyph.Span) {
      if (parent.content === child.content) parent.content = ""
      return
    }

    if (parent instanceof Glyph.Text && child instanceof Glyph.Span) {
      parent.remove(child)
      return
    }

    if (parent instanceof Glyph.ListItem) {
      if (parent.child === this.wrap(parent, child)) parent.child = null
      return
    }

    if (
      parent instanceof Glyph.Container &&
      child instanceof Glyph.LayoutChild
    ) {
      this.detachLayoutChild(parent, child)
      return
    }

    const widget = this.wrap(parent, child)
    if (!(
      parent instanceof Glyph.Container && widget instanceof Glyph.Widget
    )) {
      throw new MissingMethodError("removeChild", parent, child)
    }

    parent.remove_child(widget)
  }
}

export type Item<T extends GObject.Object> = Omit<
  Glyph.ListItem,
  "item" | "get_item"
> & {
  readonly item: T | null
  get_item(): T | null
}

export type Factory<T extends GObject.Object> = (
  item: Accessor<Item<T> | null>,
) => GnimNode

type Row<T extends GObject.Object> = {
  setValue: (value: Item<T> | null) => void
  teardown: () => void
}

/**
 * Creates a factory whose rows are made of JSX. `fn` runs once for each row and
 * gets the list item while it shows something, and null otherwise.
 */
export function createListItemFactory<T extends GObject.Object>(
  fn: Factory<T>,
): Glyph.ListItemFactory {
  const scope = getScope()
  const rows = new Map<Glyph.ListItem, Row<T>>()

  return newObject(Glyph.ListItemFactory, {
    onSetup(_, item) {
      createRoot((teardown) => {
        const [value, setValue] = createState<Item<T> | null>(null)
        rows.set(item, { setValue, teardown })
        render(null, () => fn(value), item)
      }, scope)
    },
    onTeardown(_, item) {
      rows.get(item)?.teardown()
      rows.delete(item)
    },
    onBind(_, item) {
      rows.get(item)?.setValue(item as Item<T>)
    },
    onUnbind(_, item) {
      rows.get(item)?.setValue(null)
    },
  })
}

type HexDigit =
  | "0"
  | "1"
  | "2"
  | "3"
  | "4"
  | "5"
  | "6"
  | "7"
  | "8"
  | "9"
  | "a"
  | "b"
  | "c"
  | "d"
  | "e"
  | "f"
type AnsiName =
  "black" | "red" | "green" | "yellow" | "blue" | "magenta" | "cyan" | "white"
type Attribute =
  "bold" | "dim" | "italic" | "blink" | "reverse" | "strikethrough"
type Underline = "none" | "single" | "double" | "curly" | "dotted" | "dashed"
type Space = " " | "\n" | "\t"

type Trim<S extends string> = S extends `${Space}${infer R}`
  ? Trim<R>
  : S extends `${infer R}${Space}`
    ? Trim<R>
    : S

// based on `Color.split`
type Split<
  S extends string,
  Sep extends string,
  Depth extends 0[] = [],
  Part extends string = "",
  Out extends string[] = [],
> = S extends `${infer C}${infer R}`
  ? C extends "("
    ? Split<R, Sep, [...Depth, 0], `${Part}(`, Out>
    : C extends ")"
      ? Split<
          R,
          Sep,
          Depth extends [0, ...infer D extends 0[]] ? D : [],
          `${Part})`,
          Out
        >
      : Depth extends []
        ? C extends Sep
          ? Split<R, Sep, [], "", [...Out, Trim<Part>]>
          : Split<R, Sep, [], `${Part}${C}`, Out>
        : Split<R, Sep, Depth, `${Part}${C}`, Out>
  : [...Out, Trim<Part>]

type HexLength<
  S extends string,
  N extends 0[] = [],
> = S extends `${infer C}${infer R}`
  ? Lowercase<C> extends HexDigit
    ? HexLength<R, [...N, 0]>
    : -1
  : N["length"]

type Below<
  N extends number,
  A extends 0[] = [],
  Out = never,
> = A["length"] extends N ? Out : Below<N, [...A, 0], Out | `${A["length"]}`>
type PaletteIndex = Below<256>

// never for valid text, otherwise a message that shows up in the compiler error
type ColorError<S extends string> = S extends
  "fg" | "bg" | AnsiName | `bright-${AnsiName}` | PaletteIndex
  ? never
  : S extends `#${infer H}`
    ? HexLength<H> extends 3 | 6
      ? never
      : `"${S}" is not a color`
    : S extends `gradient(${infer G})`
      ? Split<G, ","> extends [
          infer A extends string,
          ...infer C extends string[],
        ]
        ? A extends `${number}`
          ? ColorError<C[number]>
          : `"${A}" is not the angle of a gradient`
        : never
      : S extends `mix(${infer M})`
        ? Split<M, ","> extends [
            infer A extends string,
            infer B extends string,
            infer N extends string,
          ]
          ? N extends "0" | "1" | `0.${number}`
            ? ColorError<A | B>
            : `"${N}" is not an amount from 0 to 1`
          : `"${S}" is not a mix of two colors`
        : `"${S}" is not a color`

type WordError<W extends string> = W extends "" | Attribute | "underline"
  ? never
  : W extends `${"fg" | "bg" | "underline-color"}:${infer C}`
    ? ColorError<C>
    : W extends `underline:${infer U}`
      ? U extends Underline
        ? never
        : `"${U}" is not an underline`
      : W extends `${string}:${string}`
        ? `"${W}" is not part of a style`
        : `"${W}" is not an attribute`

type StyleError<S extends string> = WordError<Split<S, Space>[number]>

export type StyleValue =
  string | number | null | boolean | undefined | readonly StyleValue[]

export type ValidStyle<T> = [StyleValue] extends [T]
  ? T
  : T extends string
    ? // true for `string` and templates such as `fg:${string}`, only known at runtime
      {} extends Record<T, 1>
      ? T
      : [StyleError<T>] extends [never]
        ? T
        : StyleError<T>
    : T extends readonly unknown[]
      ? NoInfer<{ [K in keyof T]: ValidStyle<T[K]> }>
      : T

export function style<const T extends StyleValue>(
  value: ValidStyle<T>,
): Glyph.Style {
  const words = ([value] as unknown[])
    .flat(Infinity)
    .filter((word) => typeof word === "string")
  return Glyph.Style.parse(words.join(" "))
}
