code_tests = executable(
  'glyph-code-tests',
  code_sources,
  files('main.vala'),
  dependencies: code_deps,
  vala_args: ['--vapidir', code_vapidir],
)

test('glyph-code', code_tests, protocol: 'tap', args: ['--tap'])
