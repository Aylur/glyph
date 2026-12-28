# compiled from the library sources so internal classes can be tested too
tests = executable(
  'glyph-tests',
  sources + files(
    'main.vala',
    'test-application.vala',
    'test-animations.vala',
    'test-colors.vala',
    'test-editing.vala',
    'test-events.vala',
    'test-focus.vala',
    'test-frames.vala',
    'test-headless.vala',
    'test-inline.vala',
    'test-print.vala',
    'test-input.vala',
    'test-layout.vala',
    'test-list.vala',
    'test-pick.vala',
    'test-styling.vala',
    'test-text.vala',
    'test-widgets.vala',
  ),
  dependencies: deps,
)

test('glyph', tests, protocol: 'tap', args: ['--tap'])
