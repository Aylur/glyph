project(
  'glyph',
  'vala',
  'c',
  version: run_command(
    'sed',
    '-n', '''s/^  "version": "\(.*\)",$/\1/p''',
    meson.project_source_root() / 'package.json',
    check: true,
  ).stdout().strip(),
  license: 'LGPL-2.1-or-later',
  meson_version: '>= 0.62.0',
  default_options: [
    'warning_level=2',
    'werror=false',
    'c_std=gnu11',
  ],
)

name = meson.project_name()
version = meson.project_version()
prefix = get_option('prefix')
libdir = prefix / get_option('libdir')
datadir = prefix / get_option('datadir')
girpy = files('gir.py')

subdir('glyph')

if get_option('code')
  subdir('glyph-code')
endif

if get_option('markdown')
  subdir('glyph-markdown')
endif
