test_sources = files(
  'main.vala',
  'test-animations.vala',
  'test-application.vala',
  'test-colors.vala',
  'test-editing.vala',
  'test-events.vala',
  'test-focus.vala',
  'test-frames.vala',
  'test-headless.vala',
  'test-inline.vala',
  'test-input.vala',
  'test-layout.vala',
  'test-list.vala',
  'test-pick.vala',
  'test-print.vala',
  'test-styling.vala',
  'test-text.vala',
  'test-widgets.vala',
)

test(
  'glyph',
  executable(
    'glyph-tests',
    sources + test_sources,
    dependencies: deps,
    vala_args: ['--vapidir', vapidir],
  ),
  protocol: 'tap',
  args: ['--tap'],
)
