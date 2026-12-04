# Third-Party Licenses / 第三者ライセンス表記

Sousakutsukue (創作机) incorporates or bundles the following third-party open-source components. Full aggregated runtime license notices (including Flutter Engine, Skia, ICU, BoringSSL, Dart SDK, and Apache-2.0 notices) are also bundled in the Windows distribution at `data/flutter_assets/NOTICES.Z` (gzip-compressed UTF-8 text).

## Runtime & SDK Components

| Component | Version / Source | License | Attribution / Notice Location |
|---|---|---|---|
| Flutter SDK & Engine (`flutter_windows.dll`, `flutter_localizations`, `flutter_test`, `integration_test`, `flutter_driver`, `flutter_web_plugins`, `fuchsia_remote_debug_protocol`) | Flutter 3.50.0 / Dart 3.14.0 | BSD-3-Clause (SDK) + Aggregate Permissive Licenses | Copyright 2014 The Flutter Authors (full notices in `data/flutter_assets/NOTICES.Z`) |
| ICU Data (`icudtl.dat`) | Bundled with Flutter Engine | Unicode / ICU License (Permissive) | Unicode, Inc. (full text in `data/flutter_assets/NOTICES.Z`) |
| SQLite3 (`sqlite3.dll`) | Bundled via `sqlite3` 3.9.1 | Public Domain | SQLite Consortium / D. Richard Hipp |
| Material Icons (`MaterialIcons-Regular.otf`) | Bundled via Flutter Material | Apache-2.0 | Copyright Google LLC (full text in `data/flutter_assets/NOTICES.Z`) |

## Direct Runtime Dependencies (`mvp/pubspec.yaml`)

| Package | Version | License | Attribution / Notice |
|---|---|---|---|
| `characters` | `1.4.1` | BSD-3-Clause | Copyright 2019, the Dart project authors. |
| `crypto` | `3.0.8` | BSD-3-Clause | Copyright 2015, the Dart project authors. |
| `ffi` | `2.2.0` | BSD-3-Clause | Copyright 2019, the Dart project authors. |
| `file_selector` | `1.1.0` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `flutter` | `0.0.0` | BSD-3-Clause | Copyright 2014 The Flutter Authors. All rights reserved. |
| `flutter_localizations` | `0.0.0` | BSD-3-Clause (Flutter SDK) | Copyright 2014 The Flutter Authors |
| `intl` | `0.20.3` | BSD-3-Clause | Copyright 2013, the Dart project authors. |
| `path_provider` | `2.1.6` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `sqlite3` | `3.9.1` | MIT | Copyright (c) 2020 Simon Binder |
| `uuid` | `4.6.0` | MIT | Copyright (c) 2021 Yulian Kuncheff |

## Direct Development Dependencies

| Package | Version | License | Attribution / Notice |
|---|---|---|---|
| `flutter_test` | `0.0.0` | BSD-3-Clause (Flutter SDK) | Copyright 2014 The Flutter Authors |
| `integration_test` | `0.0.0` | BSD-3-Clause (Flutter SDK) | Copyright 2014 The Flutter Authors |

## Transitive Dependencies (`mvp/pubspec.lock`)

| Package | Version | License | Attribution / Notice |
|---|---|---|---|
| `args` | `2.7.0` | BSD-3-Clause | Copyright 2013, the Dart project authors. |
| `async` | `2.13.1` | BSD-3-Clause | Copyright 2015, the Dart project authors. |
| `boolean_selector` | `2.1.2` | BSD-3-Clause | Copyright 2016, the Dart project authors. |
| `clock` | `1.1.3` | Apache-2.0 | See upstream package LICENSE (Apache-2.0, Google / Dart / Flutter Authors) |
| `code_assets` | `2.2.0` | BSD-3-Clause | Copyright 2025, the Dart project authors. |
| `collection` | `1.19.1` | BSD-3-Clause | Copyright 2015, the Dart project authors. |
| `cross_file` | `0.3.5+5` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `fake_async` | `1.3.3` | Apache-2.0 | See upstream package LICENSE (Apache-2.0, Google / Dart / Flutter Authors) |
| `file` | `7.0.1` | BSD-3-Clause | Copyright 2017, the Dart project authors. All rights reserved. |
| `file_selector_android` | `0.5.2+11` | Apache-2.0 | Copyright 2013 The Flutter Authors |
| `file_selector_ios` | `0.5.3+7` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `file_selector_linux` | `0.9.4+1` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `file_selector_macos` | `0.9.5+2` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `file_selector_platform_interface` | `2.7.0` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `file_selector_web` | `0.9.5` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `file_selector_windows` | `0.9.3+6` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `fixnum` | `1.1.1` | BSD-3-Clause | Copyright 2014, the Dart project authors. |
| `flutter_driver` | `0.0.0` | BSD-3-Clause (Flutter SDK) | Copyright 2014 The Flutter Authors |
| `flutter_web_plugins` | `0.0.0` | BSD-3-Clause (Flutter SDK) | Copyright 2014 The Flutter Authors |
| `fuchsia_remote_debug_protocol` | `0.0.0` | BSD-3-Clause (Flutter SDK) | Copyright 2014 The Flutter Authors |
| `glob` | `2.2.0` | BSD-3-Clause | Copyright 2014, the Dart project authors. |
| `hooks` | `2.2.0` | BSD-3-Clause | Copyright 2025, the Dart project authors. |
| `http` | `1.6.0` | BSD-3-Clause | Copyright 2014, the Dart project authors. |
| `http_parser` | `4.1.2` | BSD-3-Clause | Copyright 2014, the Dart project authors. |
| `jni` | `1.1.2` | BSD-3-Clause | Copyright 2022, the Dart project authors. |
| `jni_flutter` | `1.0.4+1` | BSD-3-Clause | Copyright 2026, the Dart project authors. |
| `jni_util` | `1.0.0` | BSD-3-Clause | Copyright 2026, the Dart project authors. |
| `leak_tracker` | `11.0.2` | BSD-3-Clause | Copyright 2022, the Dart project authors. |
| `leak_tracker_flutter_testing` | `3.0.10` | BSD-3-Clause | Copyright 2022, the Dart project authors. |
| `leak_tracker_testing` | `3.0.2` | BSD-3-Clause | Copyright 2022, the Dart project authors. |
| `listen` | `1.0.1` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `logging` | `1.3.0` | BSD-3-Clause | Copyright 2013, the Dart project authors. |
| `matcher` | `0.12.20` | BSD-3-Clause | Copyright 2014, the Dart project authors. |
| `material_color_utilities` | `0.13.0` | Apache-2.0 | See upstream package LICENSE (Apache-2.0, Google / Dart / Flutter Authors) |
| `meta` | `1.19.0` | BSD-3-Clause | Copyright 2016, the Dart project authors. |
| `native_toolchain_c` | `0.19.6` | BSD-3-Clause | Copyright 2023, the Dart project authors. |
| `objective_c` | `9.6.4` | BSD-3-Clause | Copyright 2024, the Dart project authors. |
| `package_config` | `3.0.0` | BSD-3-Clause | Copyright 2019, the Dart project authors. |
| `path` | `1.9.1` | BSD-3-Clause | Copyright 2014, the Dart project authors. |
| `path_provider_android` | `2.3.1` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `path_provider_foundation` | `2.6.0` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `path_provider_linux` | `2.2.2` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `path_provider_platform_interface` | `2.1.3` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `path_provider_windows` | `2.3.0` | BSD-3-Clause | Copyright 2013 The Flutter Authors. All rights reserved. |
| `platform` | `3.2.0` | BSD-3-Clause | Copyright 2017, the Dart project authors. All rights reserved. |
| `plugin_platform_interface` | `2.1.8` | BSD-3-Clause | Copyright 2013 The Flutter Authors. All rights reserved. |
| `process` | `5.0.6` | BSD-3-Clause | Copyright 2013, the Dart project authors. |
| `pub_semver` | `2.2.1` | BSD-3-Clause | Copyright 2014, the Dart project authors. |
| `record_use` | `1.1.1` | BSD-3-Clause | Copyright 2024, the Dart project authors. |
| `sky_engine` | `0.0.0` | BSD-3-Clause + Aggregate Third-Party Licenses | The Flutter Authors & third-party contributors (full aggregate notices in `data/flutter_assets/NOTICES.Z`) |
| `source_span` | `1.10.2` | BSD-3-Clause | Copyright 2014, the Dart project authors. |
| `stack_trace` | `1.12.2` | BSD-3-Clause | Copyright 2014, the Dart project authors. |
| `stream_channel` | `2.1.4` | BSD-3-Clause | Copyright 2015, the Dart project authors. |
| `string_scanner` | `1.4.1` | BSD-3-Clause | Copyright 2014, the Dart project authors. |
| `sync_http` | `0.3.1` | BSD-3-Clause | Copyright 2017, the Dart project authors. |
| `term_glyph` | `1.2.2` | BSD-3-Clause | Copyright 2017, the Dart project authors. |
| `test_api` | `0.7.14` | BSD-3-Clause | Copyright 2018, the Dart project authors. |
| `typed_data` | `1.4.0` | BSD-3-Clause | Copyright 2015, the Dart project authors. |
| `vector_math` | `2.4.3` | BSD-3-Clause | Copyright 2013 The Flutter Authors |
| `vm_service` | `15.4.0` | BSD-3-Clause | Copyright 2015, the Dart project authors. |
| `web` | `1.1.2` | BSD-3-Clause | Copyright 2023, the Dart project authors. |
| `webdriver` | `3.2.0` | Apache-2.0 | See upstream package LICENSE (Apache-2.0, Google / Dart / Flutter Authors) |
| `xdg_directories` | `1.1.0` | BSD-3-Clause | Copyright 2013 The Flutter Authors. All rights reserved. |
| `yaml` | `3.1.4` | MIT | Copyright (c) 2014, the Dart project authors. |
