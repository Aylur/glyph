markdown_tests = executable(
  'glyph-markdown-tests',
  markdown_sources,
  files('main.vala'),
  dependencies: markdown_deps,
  vala_args: ['--vapidir', markdown_vapidir],
)

test('glyph-markdown', markdown_tests, protocol: 'tap', args: ['--tap'])
