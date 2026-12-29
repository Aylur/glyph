version_split = version.split('.')
api_version = version_split[0] + '.' + version_split[1]
gir = 'Glyph-' + api_version + '.gir'
typelib = 'Glyph-' + api_version + '.typelib'

config = configure_file(
  input: 'src/config.in.vala',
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
  # dependencies, but there is no vapi for it; see src/text/unibreak.vala
  meson.get_compiler('c').find_library('unibreak', has_headers: ['linebreak.h', 'graphemebreak.h']),
  meson.get_compiler('vala').find_library('posix'),
  meson.get_compiler('c').find_library('m'),
]

sources = [config] + files(
  'src/animation/animation.vala',
  'src/animation/bezier.vala',
  'src/animation/timed.vala',
  'src/application.vala',
  'src/border.vala',
  'src/buffer.vala',
  'src/canvas.vala',
  'src/color.vala',
  'src/edges.vala',
  'src/event/click.vala',
  'src/event/controller.vala',
  'src/event/dispatch.vala',
  'src/event/focus.vala',
  'src/event/key.vala',
  'src/event/motion.vala',
  'src/event/scroll.vala',
  'src/event/target.vala',
  'src/layout/bin-layout.vala',
  'src/layout/box-layout.vala',
  'src/layout/center-layout.vala',
  'src/layout/clamp-layout.vala',
  'src/layout/custom-layout.vala',
  'src/layout/fixed-layout.vala',
  'src/layout/grid-layout.vala',
  'src/layout/layout-manager.vala',
  'src/layout/overlay-layout.vala',
  'src/style.vala',
  'src/terminal/clock.vala',
  'src/terminal/event.vala',
  'src/terminal/graphics.vala',
  'src/terminal/headless.vala',
  'src/terminal/parser.vala',
  'src/terminal/terminal.vala',
  'src/terminal/tty.vala',
  'src/text/editor.vala',
  'src/text/layout.vala',
  'src/text/span.vala',
  'src/text/unibreak.vala',
  'src/text/width.vala',
  'src/texture.vala',
  'src/view/filter.vala',
  'src/view/list-item.vala',
  'src/view/list-view.vala',
  'src/view/section.vala',
  'src/view/selection.vala',
  'src/view/sort.vala',
  'src/widget/box.vala',
  'src/widget/button.vala',
  'src/widget/clamp.vala',
  'src/widget/container.vala',
  'src/widget/editable.vala',
  'src/widget/fill.vala',
  'src/widget/grid.vala',
  'src/widget/image.vala',
  'src/widget/inline.vala',
  'src/widget/input.vala',
  'src/widget/meter.vala',
  'src/widget/overlay.vala',
  'src/widget/range.vala',
  'src/widget/root.vala',
  'src/widget/scrollable.vala',
  'src/widget/separator.vala',
  'src/widget/slider.vala',
  'src/widget/spinner.vala',
  'src/widget/static.vala',
  'src/widget/text-view.vala',
  'src/widget/text.vala',
  'src/widget/thumb.vala',
  'src/widget/track.vala',
  'src/widget/viewport.vala',
  'src/widget/widget.vala',
  'src/widget/window.vala',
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

glyph_dep = declare_dependency(
  link_with: lib,
  include_directories: include_directories('.'),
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

subdir('tests')
