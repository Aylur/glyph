markdown_name = 'glyph-markdown'
markdown_gir = 'GlyphMarkdown-' + api_version + '.gir'
markdown_typelib = 'GlyphMarkdown-' + api_version + '.typelib'
markdown_vapidir = meson.current_source_dir() / 'src'

markdown_sources = files(
  'src/block-item.vala',
  'src/entity.vala',
  'src/inline-item.vala',
  'src/markdown.vala',
  'src/parser.vala',
)

markdown_deps = [
  pkgconfig_deps,
  glyph_dep,
  dependency('md4c'),
]

markdown_lib = library(
  markdown_name,
  markdown_sources,
  dependencies: markdown_deps,
  vala_args: ['--vapi-comments', '--vapidir', markdown_vapidir],
  vala_header: markdown_name + '.h',
  vala_vapi: markdown_name + '-' + api_version + '.vapi',
  version: version,
  install: true,
  install_dir: [true, true, true],
)

markdown_gir_tgt = custom_target(
  markdown_gir,
  command: [
    find_program('python3', 'python'),
    girpy,
    '--package', markdown_name,
    '--pkg', 'md4c',
    '--pkg', name + '-' + api_version,
    '--vapidir', markdown_vapidir,
    '--vapidir', meson.current_build_dir() / '..' / 'glyph',
    '@OUTPUT@',
    markdown_sources,
  ],
  input: markdown_sources,
  depends: [lib, markdown_lib],
  output: markdown_gir,
  install: true,
  install_dir: datadir / 'gir-1.0',
)

custom_target(
  markdown_typelib,
  command: [
    find_program('g-ir-compiler'),
    '--output', '@OUTPUT@',
    '--shared-library', libdir / '@PLAINNAME@',
    '--includedir', meson.current_build_dir() / '..' / 'glyph',
    meson.current_build_dir() / markdown_gir,
  ],
  input: markdown_lib,
  output: markdown_typelib,
  depends: [markdown_lib, markdown_gir_tgt, gir_tgt],
  install: true,
  install_dir: libdir / 'girepository-1.0',
)

import('pkgconfig').generate(
  markdown_lib,
  name: markdown_name,
  description: 'Markdown for Glyph',
  filebase: markdown_name + '-' + api_version,
  version: version,
  requires: [name + '-' + api_version],
  requires_private: ['md4c'],
  install_dir: libdir / 'pkgconfig',
)

subdir('tests')
