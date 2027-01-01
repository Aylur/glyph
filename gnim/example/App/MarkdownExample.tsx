import Gio from "gi://Gio?version=2.0"
import Glyph from "gi://Glyph?version=0.1"
import GlyphCode from "gi://GlyphCode?version=0.1"
import GlyphMarkdown from "gi://GlyphMarkdown?version=0.1"
import { onCleanup } from "gnim"
import { fetchLanguage } from "./language"

const content = `# Title

Text can be *italic*, **bold**, ***both***, ~~crossed out~~ or \`code\`.
A single line break continues the paragraph,\\
but a trailing backslash starts a new line.

Links can be [named](https://example.com), <https://example.com> or
bare like https://example.com. Images show their description:
![a sunset](sunset.png), or their path without one: ![](sunset.png).

Entities such as &copy; &rarr; &hearts; are decoded, \\*escapes\\* are kept
and <b>HTML</b> is shown as text.

## Heading 2
### Heading 3
#### Heading 4
##### Heading 5
###### Heading 6

- bullet
- list
  - nested
    - deeper

3. ordered list
4. starting at three

- [x] done
- [ ] to do

* loose list

  with a second paragraph

* and space between its entries

> A quote with **markup**
>
> > and a quote inside

| Left | Center | Right |
| :--- | :----: | ----: |
| a    | *b*    | 1     |
| long | \`cell\` | 1000  |

---

\`\`\`js
function greet(name) {
  return "hello " + name
}
\`\`\`

    indented code without a language
`

const { BOLD, ITALIC, STRIKETHROUGH, CODE, IMAGE } = GlyphMarkdown.InlineFlags

function createText(content: string, style: string) {
  const text = new Glyph.Text({ style: Glyph.Style.parse(style) })
  text.append(new Glyph.Span({ content }))
  return text
}

function createInline(item: GlyphMarkdown.InlineItem) {
  const { content, flags, link, source } = item
  const style: string[] = []

  if (flags & BOLD) style.push("bold fg:yellow")
  if (flags & ITALIC) style.push("italic fg:magenta")
  if (flags & STRIKETHROUGH) style.push("strikethrough dim")
  if (flags & CODE) style.push("fg:black bg:cyan")
  if (link) style.push("underline:curly fg:cyan")
  if (flags & IMAGE) style.push("underline:dotted fg:red")

  return new Glyph.Span({
    content: flags & IMAGE ? `▣ ${content}` : content,
    style: style.length > 0 ? Glyph.Style.parse(style.join(" ")) : null,
    link: link ?? source,
  })
}

function createHeading(item: GlyphMarkdown.HeadingItem) {
  const box = new Glyph.Box({ spacing: 1 })
  box.append(createText("#".repeat(item.level), "dim fg:green"))
  box.append(item.create_text(Glyph.Style.parse("bold fg:green")))
  return box
}

function createParagraph(item: GlyphMarkdown.ParagraphItem) {
  const quoted = item.parent instanceof GlyphMarkdown.QuoteItem
  return item.create_text(quoted ? Glyph.Style.parse("italic") : null)
}

function createQuote(item: GlyphMarkdown.QuoteItem) {
  const box = new Glyph.Box({
    orientation: Glyph.Orientation.VERTICAL,
    spacing: 1,
    border: Glyph.Border.heavy(
      Glyph.Style.parse("fg:yellow"),
      Glyph.Sides.LEFT,
    ),
    padding: Glyph.Edges.symmetric(2, 0),
  })
  for (const child of item.create_children()) box.append(child)
  return box
}

function createList(item: GlyphMarkdown.ListItem) {
  const box = new Glyph.Box({
    orientation: Glyph.Orientation.VERTICAL,
    spacing: item.tight ? 0 : 1,
  })
  for (const child of item.create_children()) box.append(child)
  return box
}

function createMarker(item: GlyphMarkdown.ListEntryItem) {
  const list = item.parent
  if (item.task === GlyphMarkdown.TaskState.CHECKED) {
    return createText("[✓]", "fg:green")
  }
  if (item.task === GlyphMarkdown.TaskState.UNCHECKED) {
    return createText("[ ]", "fg:red")
  }
  if (list instanceof GlyphMarkdown.ListItem && list.ordered) {
    return createText(`${list.start + item.index})`, "bold fg:blue")
  }
  return createText("→", "fg:blue")
}

function createListEntry(item: GlyphMarkdown.ListEntryItem) {
  const list = item.parent
  const tight = list instanceof GlyphMarkdown.ListItem && list.tight
  const content = new Glyph.Box({
    hexpand: true,
    orientation: Glyph.Orientation.VERTICAL,
    spacing: tight ? 0 : 1,
  })
  for (const child of item.create_children()) content.append(child)

  const box = new Glyph.Box({ spacing: 1 })
  box.append(createMarker(item))
  box.append(content)
  return box
}

function createTableCell(item: GlyphMarkdown.TableCellItem) {
  const text = item.create_text(
    item.row === 0 ? Glyph.Style.parse("bold fg:blue") : null,
  )
  text.halign = item.align
  text.padding = Glyph.Edges.symmetric(2, 0)
  return text
}

function createTable(item: GlyphMarkdown.TableItem) {
  const grid = new Glyph.Grid({
    halign: Glyph.Align.START,
    innerLines: Glyph.GridLines.ROWS | Glyph.GridLines.COLUMNS,
    lines: Glyph.Border.double(Glyph.Style.parse("fg:blue"), Glyph.Sides.ALL),
  })
  for (const cell of item.get_cells()) {
    grid.attach(createTableCell(cell), cell.column, cell.row, 1, 1)
  }
  return grid
}

function createCode(
  item: GlyphMarkdown.CodeItem,
  cancellable: Gio.Cancellable,
) {
  const code = new GlyphCode.Code({ content: item.content })
  if (item.language) {
    fetchLanguage(item.language, cancellable).then(code.set_language.bind(code))
  }
  const box = new Glyph.Box({
    border: Glyph.Border.rounded(null, Glyph.Sides.ALL),
  })
  box.append(code)
  return box
}

export function MarkdownExample() {
  const cancellable = new Gio.Cancellable()

  function setup(markdown: GlyphMarkdown.Markdown) {
    markdown.set_inline_factory(createInline)
    markdown.set_block_factory((item) => {
      if (item instanceof GlyphMarkdown.HeadingItem) {
        return createHeading(item)
      }
      if (item instanceof GlyphMarkdown.ParagraphItem) {
        return createParagraph(item)
      }
      if (item instanceof GlyphMarkdown.QuoteItem) {
        return createQuote(item)
      }
      if (item instanceof GlyphMarkdown.ListItem) {
        return createList(item)
      }
      if (item instanceof GlyphMarkdown.ListEntryItem) {
        return createListEntry(item)
      }
      if (item instanceof GlyphMarkdown.TableItem) {
        return createTable(item)
      }
      if (item instanceof GlyphMarkdown.CodeItem) {
        return createCode(item, cancellable)
      }
      if (item instanceof GlyphMarkdown.RuleItem) {
        return new Glyph.Separator({
          grapheme: "╌",
          style: Glyph.Style.parse("fg:yellow"),
        })
      }
      return item.create_default()
    })
  }

  onCleanup(() => cancellable.cancel())

  return (
    <Glyph.Clamp maximumSize={80} halign={Glyph.Align.START}>
      <Glyph.Box spacing={1} orientation={Glyph.Orientation.VERTICAL}>
        <GlyphMarkdown.Markdown hexpand content={content} />
        <GlyphMarkdown.Markdown hexpand content={content} ref={setup} />
      </Glyph.Box>
    </Glyph.Clamp>
  )
}
