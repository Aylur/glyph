code_name = 'glyph-code'
code_gir = 'GlyphCode-' + api_version + '.gir'
code_typelib = 'GlyphCode-' + api_version + '.typelib'
code_vapidir = meson.current_source_dir() / 'src'

code_sources = files(
  'src/code.vala',
  'src/fetch.vala',
  'src/language.vala',
  'src/predicate.vala',
  'src/theme.vala',
)

code_deps = [
  pkgconfig_deps,
  glyph_dep,
  dependency('gmodule-2.0'),
  dependency('tree-sitter'),
]

code_lib = library(
  code_name,
  code_sources,
  dependencies: code_deps,
  vala_args: ['--vapi-comments', '--vapidir', code_vapidir],
  vala_header: code_name + '.h',
  vala_vapi: code_name + '-' + api_version + '.vapi',
  version: version,
  install: true,
  install_dir: [true, true, true],
)

code_gir_tgt = custom_target(
  code_gir,
  command: [
    find_program('python3', 'python'),
    girpy,
    '--package', code_name,
    '--pkg', 'gmodule-2.0',
    '--pkg', 'tree-sitter',
    '--pkg', name + '-' + api_version,
    '--vapidir', code_vapidir,
    '--vapidir', meson.current_build_dir() / '..' / 'glyph',
    '@OUTPUT@',
    code_sources,
  ],
  input: code_sources,
  depends: [lib, code_lib],
  output: code_gir,
  install: true,
  install_dir: datadir / 'gir-1.0',
)

custom_target(
  code_typelib,
  command: [
    find_program('g-ir-compiler'),
    '--output', '@OUTPUT@',
    '--shared-library', libdir / '@PLAINNAME@',
    '--includedir', meson.current_build_dir() / '..' / 'glyph',
    meson.current_build_dir() / code_gir,
  ],
  input: code_lib,
  output: code_typelib,
  depends: [code_lib, code_gir_tgt, gir_tgt],
  install: true,
  install_dir: libdir / 'girepository-1.0',
)

import('pkgconfig').generate(
  code_lib,
  name: code_name,
  description: 'Highlighted code for Glyph',
  filebase: code_name + '-' + api_version,
  version: version,
  requires: [name + '-' + api_version],
  requires_private: ['tree-sitter', 'gmodule-2.0'],
  install_dir: libdir / 'pkgconfig',
)

subdir('tests')
