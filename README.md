# Glyph

A TUI toolkit.

> [!IMPORTANT]
>
> This project is not entirely, but very much vibe-coded. I did spend time
> making sure I'm happy with its public API and I monitored Claude and made sure
> the architecture makes sense. The test suite is very much sloppy though.

## Documentation

- [Glyph](https://glyph.aylur.dev/)
- [GlyphCode](https://glyph.aylur.dev/code/): highlighted code for Glyph
- [GlyphMarkdown](https://glyph.aylur.dev/markdown/): Markdown for Glyph

## Install

Glyph depends on GLib and
[libunibreak](https://github.com/adah1972/libunibreak). Additionally, GlyphCode
depends [tree-sitter](https://github.com/tree-sitter/tree-sitter) and
GlyphMarkdown depends on [md4c](https://github.com/mity/md4c).

```sh
meson setup build
meson install -C build
```

## Example

```vala
int main(string[] args) {
    var app = new Glyph.Application();

    app.activate.connect(() => {
        var text = new Glyph.Text() {
            halign = CENTER,
            valign = CENTER,
        };
        text.append(new Glyph.Span("Hello, world!"));

        var keys = new Glyph.KeyController();
        keys.key_pressed.connect((event) => {
            if (event.to_string() != "ctrl+c") return false;
            app.quit();
            return true;
        });

        var window = new Glyph.Window(app) { child = text };
        window.add_controller(keys);
        window.present();
    });

    return app.run(args);
}
```

```sh
valac --pkg gio-2.0 --pkg glyph-0.1 main.vala
```

## Gnim

Glyph provides a renderer for [Gnim](https://gnimjs.dev/).

```sh
pnpm add gnim github:Aylur/glyph
```

```tsx
import Glyph from "gi://Glyph?version=0.1"
import { createState, render } from "gnim"
import { GlyphRenderer } from "@gnim-js/glyph"

const app = new Glyph.Application()

function Counter() {
  const [count, setCount] = createState(0)

  function onKey(event: Glyph.KeyEvent) {
    if (event.to_string() !== "ctrl+c") return false
    app.quit()
    return true
  }

  return (
    <Glyph.Window application={app} ref={(self) => self.present()}>
      <Glyph.KeyController onKeyPressed={(_, event) => onKey(event)} />
      <Glyph.Button
        halign={Glyph.Align.CENTER}
        valign={Glyph.Align.CENTER}
        border={Glyph.Border.rounded(null, Glyph.Sides.ALL)}
        onClicked={() => setCount((n) => n + 1)}
      >
        <Glyph.Text>Clicked {count} times</Glyph.Text>
      </Glyph.Button>
    </Glyph.Window>
  )
}

app.connect("activate", () => {
  const renderer = new GlyphRenderer()
  const dispose = render(renderer, Counter)
  app.connect("shutdown", dispose)
})

await app.runAsync()
```

[gnim/example](./gnim/example) shows most available widgets.

## TODO

- [ ] Right-to-left text and layouts
- [ ] `GridView`
- [ ] `ColumnView`
- [ ] `TreeView`
