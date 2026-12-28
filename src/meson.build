version_split = version.split('.')
api_version = version_split[0] + '.' + version_split[1]
gir = 'Glyph-' + api_version + '.gir'
typelib = 'Glyph-' + api_version + '.typelib'

config = configure_file(
  input: 'config.in.vala',
  output: 'config.vala',
  configuration: {
    'API_VERSION': api_version,
    'VERSION': version,
    'MAJOR_VERSION': version_split[0],
    'MINOR_VERSION': version_split[1],
    'MICRO_VERSION': version_split[2],
  },
)

pkgconfig_deps = [
  dependency('glib-2.0'),
  dependency('gobject-2.0'),
  dependency('gio-2.0'),
]

deps = pkgconfig_deps + [
  # found through the C compiler since meson passes `--pkg` to valac for pkg-config
  # dependencies, but there is no vapi for it; see text/unibreak.vala
  meson.get_compiler('c').find_library('unibreak', has_headers: ['linebreak.h', 'graphemebreak.h']),
  meson.get_compiler('vala').find_library('posix'),
  meson.get_compiler('c').find_library('m'),
]

sources = [config] + files(
  'animation/animation.vala',
  'application.vala',
  'animation/bezier.vala',
  'animation/timed.vala',
  'event/click.vala',
  'event/controller.vala',
  'event/dispatch.vala',
  'event/focus.vala',
  'event/key.vala',
  'event/motion.vala',
  'event/scroll.vala',
  'event/target.vala',
  'layout/bin-layout.vala',
  'layout/box-layout.vala',
  'layout/center-layout.vala',
  'layout/clamp-layout.vala',
  'layout/custom-layout.vala',
  'layout/fixed-layout.vala',
  'layout/grid-layout.vala',
  'layout/layout-manager.vala',
  'layout/overlay-layout.vala',
  'text/editor.vala',
  'text/layout.vala',
  'text/span.vala',
  'text/unibreak.vala',
  'text/width.vala',
  'terminal/clock.vala',
  'terminal/event.vala',
  'terminal/graphics.vala',
  'terminal/headless.vala',
  'terminal/parser.vala',
  'terminal/terminal.vala',
  'terminal/tty.vala',
  'view/filter.vala',
  'view/list-item.vala',
  'view/list-view.vala',
  'view/section.vala',
  'view/selection.vala',
  'view/sort.vala',
  'widget/box.vala',
  'widget/button.vala',
  'widget/clamp.vala',
  'widget/container.vala',
  'widget/editable.vala',
  'widget/fill.vala',
  'widget/grid.vala',
  'widget/image.vala',
  'widget/inline.vala',
  'widget/input.vala',
  'widget/meter.vala',
  'widget/overlay.vala',
  'widget/range.vala',
  'widget/root.vala',
  'widget/scrollable.vala',
  'widget/separator.vala',
  'widget/slider.vala',
  'widget/spinner.vala',
  'widget/static.vala',
  'widget/text-view.vala',
  'widget/text.vala',
  'widget/thumb.vala',
  'widget/track.vala',
  'widget/viewport.vala',
  'widget/widget.vala',
  'widget/window.vala',
  'border.vala',
  'buffer.vala',
  'canvas.vala',
  'color.vala',
  'edges.vala',
  'style.vala',
  'texture.vala',
)

lib = library(
  name,
  sources,
  dependencies: deps,
  vala_args: ['--vapi-comments'],
  vala_header: name + '.h',
  vala_vapi: name + '-' + api_version + '.vapi',
  version: version,
  install: true,
  install_dir: [true, true, true],
)

gir_tgt = custom_target(
  gir,
  command: [
    find_program('python3', 'python'),
    girpy,
    '@OUTPUT@',
    sources,
  ],
  input: sources,
  depends: lib,
  output: gir,
  install: true,
  install_dir: datadir / 'gir-1.0',
)

custom_target(
  typelib,
  command: [
    find_program('g-ir-compiler'),
    '--output', '@OUTPUT@',
    '--shared-library', libdir / '@PLAINNAME@',
    meson.current_build_dir() / gir,
  ],
  input: lib,
  output: typelib,
  depends: [lib, gir_tgt],
  install: true,
  install_dir: libdir / 'girepository-1.0',
)

import('pkgconfig').generate(
  lib,
  name: name,
  filebase: name + '-' + api_version,
  version: version,
  requires: pkgconfig_deps,
  requires_private: ['libunibreak'],
  install_dir: libdir / 'pkgconfig',
)
