# Third-party licenses

GlucoFree itself is licensed under GPL-3.0-only (see `LICENSE`).
This inventory records third-party components resolved at the time of
generation. It is a technical inventory, not legal advice.

## How this file is generated

Run `python3 tool/license_inventory.py` after changing dependencies.
The script parses `pubspec.lock`, downloads each exact hosted archive
from pub.dev, and classifies its LICENSE/COPYING text with conservative
heuristics. Unrecognised texts are marked `UNKNOWN`, never guessed.
Native, asset and service entries below are maintained manually in the
same script and must be reviewed when those components change.

## Pub packages (147 resolved)

| Package | Version | Use | License (SPDX where identified) | Source |
|---|---:|---|---|---|
| android_file_picker | 2.2.2 | transitive | MIT | [pub.dev](https://pub.dev/packages/android_file_picker/versions/2.2.2) |
| archive | 4.7.1 | transitive | MIT | [pub.dev](https://pub.dev/packages/archive/versions/4.7.1) |
| args | 2.7.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/args/versions/2.7.0) |
| async | 2.13.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/async/versions/2.13.1) |
| audioplayers | 6.8.1 | runtime (direct) | MIT | [pub.dev](https://pub.dev/packages/audioplayers/versions/6.8.1) |
| audioplayers_android | 5.3.0 | transitive | MIT | [pub.dev](https://pub.dev/packages/audioplayers_android/versions/5.3.0) |
| audioplayers_darwin | 6.5.0 | transitive | MIT | [pub.dev](https://pub.dev/packages/audioplayers_darwin/versions/6.5.0) |
| audioplayers_linux | 4.3.0 | transitive | MIT | [pub.dev](https://pub.dev/packages/audioplayers_linux/versions/4.3.0) |
| audioplayers_platform_interface | 7.2.0 | transitive | MIT | [pub.dev](https://pub.dev/packages/audioplayers_platform_interface/versions/7.2.0) |
| audioplayers_web | 5.3.0 | transitive | MIT | [pub.dev](https://pub.dev/packages/audioplayers_web/versions/5.3.0) |
| audioplayers_windows | 4.4.1 | transitive | MIT | [pub.dev](https://pub.dev/packages/audioplayers_windows/versions/4.4.1) |
| barcode | 2.2.9 | transitive | Apache-2.0 | [pub.dev](https://pub.dev/packages/barcode/versions/2.2.9) |
| bidi | 2.0.13 | transitive | MIT | [pub.dev](https://pub.dev/packages/bidi/versions/2.0.13) |
| bluetooth_low_energy | 6.2.0 | runtime (direct) | MIT | [pub.dev](https://pub.dev/packages/bluetooth_low_energy/versions/6.2.0) |
| bluetooth_low_energy_android | 6.2.1 | transitive | MIT | [pub.dev](https://pub.dev/packages/bluetooth_low_energy_android/versions/6.2.1) |
| bluetooth_low_energy_darwin | 6.2.1 | transitive | MIT | [pub.dev](https://pub.dev/packages/bluetooth_low_energy_darwin/versions/6.2.1) |
| bluetooth_low_energy_linux | 6.2.1 | transitive | MIT | [pub.dev](https://pub.dev/packages/bluetooth_low_energy_linux/versions/6.2.1) |
| bluetooth_low_energy_platform_interface | 6.2.1 | transitive | MIT | [pub.dev](https://pub.dev/packages/bluetooth_low_energy_platform_interface/versions/6.2.1) |
| bluetooth_low_energy_windows | 6.2.1 | transitive | MIT | [pub.dev](https://pub.dev/packages/bluetooth_low_energy_windows/versions/6.2.1) |
| bluez | 0.8.3 | transitive | MPL-2.0 | [pub.dev](https://pub.dev/packages/bluez/versions/0.8.3) |
| boolean_selector | 2.1.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/boolean_selector/versions/2.1.2) |
| cgm_aidex | 1.0.0 | runtime (direct) | MIT | `"third_party/openglucose/packages/cgm_aidex"` (OpenGlucose) |
| cgm_ble | 1.0.0 | runtime (direct) | MIT | `"third_party/openglucose/packages/cgm_ble"` (OpenGlucose) |
| cgm_ble_flutter | 1.1.0 | runtime (direct) | MIT | `"third_party/openglucose/packages/cgm_ble_flutter"` (OpenGlucose) |
| cgm_core | 1.0.0 | runtime (direct) | MIT | `"third_party/openglucose/packages/cgm_core"` (OpenGlucose) |
| characters | 1.4.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/characters/versions/1.4.1) |
| clock | 1.1.3 | transitive | Apache-2.0 | [pub.dev](https://pub.dev/packages/clock/versions/1.1.3) |
| code_assets | 2.2.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/code_assets/versions/2.2.0) |
| collection | 1.19.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/collection/versions/1.19.1) |
| convert | 3.1.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/convert/versions/3.1.2) |
| cross_file | 0.3.5+5 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/cross_file/versions/0.3.5+5) |
| crypto | 3.0.8 | transitive | Apache-2.0 OR BSD-3-Clause | [pub.dev](https://pub.dev/packages/crypto/versions/3.0.8) |
| cupertino_ui | 1.1.7 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/cupertino_ui/versions/1.1.7) |
| dbus | 0.7.15 | transitive | MPL-2.0 | [pub.dev](https://pub.dev/packages/dbus/versions/0.7.15) |
| fake_async | 1.3.3 | transitive | Apache-2.0 | [pub.dev](https://pub.dev/packages/fake_async/versions/1.3.3) |
| ffi | 2.2.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/ffi/versions/2.2.0) |
| ffi_leak_tracker | 0.1.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/ffi_leak_tracker/versions/0.1.2) |
| file | 7.0.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/file/versions/7.0.1) |
| file_picker | 13.4.1 | runtime (direct) | MIT | [pub.dev](https://pub.dev/packages/file_picker/versions/13.4.1) |
| file_picker_darwin | 2.5.2 | transitive | MIT | [pub.dev](https://pub.dev/packages/file_picker_darwin/versions/2.5.2) |
| file_picker_linux | 2.0.5 | transitive | MIT | [pub.dev](https://pub.dev/packages/file_picker_linux/versions/2.0.5) |
| file_picker_platform_interface | 4.3.0 | transitive | MIT | [pub.dev](https://pub.dev/packages/file_picker_platform_interface/versions/4.3.0) |
| file_picker_web | 4.2.2 | transitive | MIT | [pub.dev](https://pub.dev/packages/file_picker_web/versions/4.2.2) |
| file_selector_linux | 0.9.4+1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/file_selector_linux/versions/0.9.4+1) |
| file_selector_macos | 0.9.5+2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/file_selector_macos/versions/0.9.5+2) |
| file_selector_platform_interface | 2.7.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/file_selector_platform_interface/versions/2.7.0) |
| file_selector_windows | 0.9.3+6 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/file_selector_windows/versions/0.9.3+6) |
| fixnum | 1.1.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/fixnum/versions/1.1.1) |
| flutter | 0.0.0 | runtime (direct) | BSD-3-Clause | Flutter SDK |
| flutter_blue_plus | 1.36.8 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_blue_plus/versions/1.36.8) |
| flutter_blue_plus_android | 7.0.4 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_blue_plus_android/versions/7.0.4) |
| flutter_blue_plus_darwin | 7.0.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_blue_plus_darwin/versions/7.0.3) |
| flutter_blue_plus_linux | 7.0.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_blue_plus_linux/versions/7.0.3) |
| flutter_blue_plus_platform_interface | 7.0.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_blue_plus_platform_interface/versions/7.0.0) |
| flutter_blue_plus_web | 7.0.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_blue_plus_web/versions/7.0.2) |
| flutter_lints | 6.0.0 | dev (direct) | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_lints/versions/6.0.0) |
| flutter_localizations | 0.0.0 | transitive | BSD-3-Clause | Flutter SDK |
| flutter_plugin_android_lifecycle | 2.0.35 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_plugin_android_lifecycle/versions/2.0.35) |
| flutter_secure_storage | 11.2.0 | runtime (direct) | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_secure_storage/versions/11.2.0) |
| flutter_secure_storage_darwin | 0.4.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_secure_storage_darwin/versions/0.4.3) |
| flutter_secure_storage_linux | 3.0.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_secure_storage_linux/versions/3.0.3) |
| flutter_secure_storage_platform_interface | 2.1.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_secure_storage_platform_interface/versions/2.1.1) |
| flutter_secure_storage_web | 2.1.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_secure_storage_web/versions/2.1.1) |
| flutter_secure_storage_windows | 4.2.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/flutter_secure_storage_windows/versions/4.2.2) |
| flutter_test | 0.0.0 | dev (direct) | BSD-3-Clause | Flutter SDK |
| flutter_web_plugins | 0.0.0 | transitive | BSD-3-Clause | Flutter SDK |
| hooks | 2.2.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/hooks/versions/2.2.0) |
| http | 1.6.0 | runtime (direct) | BSD-3-Clause | [pub.dev](https://pub.dev/packages/http/versions/1.6.0) |
| http_parser | 4.1.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/http_parser/versions/4.1.2) |
| image | 4.13.1 | runtime (direct) | MIT | [pub.dev](https://pub.dev/packages/image/versions/4.13.1) |
| image_picker | 1.2.4 | runtime (direct) | Apache-2.0 OR BSD-3-Clause | [pub.dev](https://pub.dev/packages/image_picker/versions/1.2.4) |
| image_picker_android | 0.8.13+25 | transitive | Apache-2.0 OR BSD-3-Clause | [pub.dev](https://pub.dev/packages/image_picker_android/versions/0.8.13+25) |
| image_picker_for_web | 3.1.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/image_picker_for_web/versions/3.1.1) |
| image_picker_ios | 0.8.13+16 | transitive | Apache-2.0 OR BSD-3-Clause | [pub.dev](https://pub.dev/packages/image_picker_ios/versions/0.8.13+16) |
| image_picker_linux | 0.2.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/image_picker_linux/versions/0.2.2) |
| image_picker_macos | 0.2.2+1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/image_picker_macos/versions/0.2.2+1) |
| image_picker_platform_interface | 2.11.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/image_picker_platform_interface/versions/2.11.2) |
| image_picker_windows | 0.2.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/image_picker_windows/versions/0.2.2) |
| intl | 0.20.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/intl/versions/0.20.3) |
| jni | 1.2.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/jni/versions/1.2.1) |
| jni_flutter | 1.1.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/jni_flutter/versions/1.1.0) |
| jni_util | 1.0.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/jni_util/versions/1.0.0) |
| leak_tracker | 11.0.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/leak_tracker/versions/11.0.2) |
| leak_tracker_flutter_testing | 3.0.10 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/leak_tracker_flutter_testing/versions/3.0.10) |
| leak_tracker_testing | 3.0.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/leak_tracker_testing/versions/3.0.2) |
| lints | 6.1.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/lints/versions/6.1.0) |
| listen | 1.0.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/listen/versions/1.0.1) |
| logging | 1.3.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/logging/versions/1.3.0) |
| matcher | 0.12.20 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/matcher/versions/0.12.20) |
| material_color_utilities | 0.13.0 | transitive | Apache-2.0 | [pub.dev](https://pub.dev/packages/material_color_utilities/versions/0.13.0) |
| material_ui | 1.11.1 | runtime (direct) | BSD-3-Clause | [pub.dev](https://pub.dev/packages/material_ui/versions/1.11.1) |
| meta | 1.19.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/meta/versions/1.19.0) |
| mime | 2.1.0 | transitive | Apache-2.0 OR BSD-3-Clause | [pub.dev](https://pub.dev/packages/mime/versions/2.1.0) |
| mobile_scanner | 7.5.0 | runtime (direct) | BSD-3-Clause | [pub.dev](https://pub.dev/packages/mobile_scanner/versions/7.5.0) |
| objective_c | 9.6.4 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/objective_c/versions/9.6.4) |
| package_config | 3.0.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/package_config/versions/3.0.0) |
| path | 1.9.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/path/versions/1.9.1) |
| path_parsing | 1.1.0 | transitive | MIT | [pub.dev](https://pub.dev/packages/path_parsing/versions/1.1.0) |
| path_provider | 2.1.6 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/path_provider/versions/2.1.6) |
| path_provider_android | 2.3.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/path_provider_android/versions/2.3.1) |
| path_provider_foundation | 2.6.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/path_provider_foundation/versions/2.6.0) |
| path_provider_linux | 2.2.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/path_provider_linux/versions/2.2.2) |
| path_provider_platform_interface | 2.1.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/path_provider_platform_interface/versions/2.1.3) |
| path_provider_windows | 2.3.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/path_provider_windows/versions/2.3.0) |
| pdf | 3.13.1 | runtime (direct) | Apache-2.0 | [pub.dev](https://pub.dev/packages/pdf/versions/3.13.1) |
| petitparser | 7.1.0 | transitive | MIT | [pub.dev](https://pub.dev/packages/petitparser/versions/7.1.0) |
| platform | 3.2.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/platform/versions/3.2.0) |
| plugin_platform_interface | 2.1.8 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/plugin_platform_interface/versions/2.1.8) |
| pointycastle | 4.0.0 | runtime (direct) | MIT | [pub.dev](https://pub.dev/packages/pointycastle/versions/4.0.0) |
| posix | 6.5.4 | transitive | MIT | [pub.dev](https://pub.dev/packages/posix/versions/6.5.4) |
| pub_semver | 2.2.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/pub_semver/versions/2.2.1) |
| qr | 3.0.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/qr/versions/3.0.3) |
| record_use | 1.1.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/record_use/versions/1.1.1) |
| rxdart | 0.28.0 | transitive | Apache-2.0 | [pub.dev](https://pub.dev/packages/rxdart/versions/0.28.0) |
| shared_preferences | 2.5.6 | runtime (direct) | BSD-3-Clause | [pub.dev](https://pub.dev/packages/shared_preferences/versions/2.5.6) |
| shared_preferences_android | 2.5.5 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/shared_preferences_android/versions/2.5.5) |
| shared_preferences_foundation | 2.6.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/shared_preferences_foundation/versions/2.6.2) |
| shared_preferences_linux | 2.4.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/shared_preferences_linux/versions/2.4.1) |
| shared_preferences_platform_interface | 2.4.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/shared_preferences_platform_interface/versions/2.4.2) |
| shared_preferences_web | 2.4.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/shared_preferences_web/versions/2.4.3) |
| shared_preferences_windows | 2.4.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/shared_preferences_windows/versions/2.4.1) |
| sky_engine | 0.0.0 | transitive | BSD-3-Clause | Flutter SDK |
| source_span | 1.10.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/source_span/versions/1.10.2) |
| stack_trace | 1.12.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/stack_trace/versions/1.12.2) |
| stream_channel | 2.1.4 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/stream_channel/versions/2.1.4) |
| string_scanner | 1.4.1 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/string_scanner/versions/1.4.1) |
| synchronized | 3.6.1+1 | transitive | MIT | [pub.dev](https://pub.dev/packages/synchronized/versions/3.6.1+1) |
| term_glyph | 1.2.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/term_glyph/versions/1.2.2) |
| test_api | 0.7.14 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/test_api/versions/0.7.14) |
| typed_data | 1.4.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/typed_data/versions/1.4.0) |
| url_launcher | 6.3.3 | runtime (direct) | BSD-3-Clause | [pub.dev](https://pub.dev/packages/url_launcher/versions/6.3.3) |
| url_launcher_android | 6.3.35 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/url_launcher_android/versions/6.3.35) |
| url_launcher_ios | 6.4.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/url_launcher_ios/versions/6.4.2) |
| url_launcher_linux | 3.2.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/url_launcher_linux/versions/3.2.3) |
| url_launcher_macos | 3.2.6 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/url_launcher_macos/versions/3.2.6) |
| url_launcher_platform_interface | 2.3.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/url_launcher_platform_interface/versions/2.3.2) |
| url_launcher_web | 2.4.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/url_launcher_web/versions/2.4.3) |
| url_launcher_windows | 3.1.6 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/url_launcher_windows/versions/3.1.6) |
| uuid | 4.6.0 | transitive | MIT | [pub.dev](https://pub.dev/packages/uuid/versions/4.6.0) |
| vector_math | 2.4.3 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/vector_math/versions/2.4.3) |
| vm_service | 15.4.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/vm_service/versions/15.4.0) |
| web | 1.1.2 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/web/versions/1.1.2) |
| win32 | 6.4.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/win32/versions/6.4.0) |
| windows_file_picker | 2.0.2 | transitive | MIT | [pub.dev](https://pub.dev/packages/windows_file_picker/versions/2.0.2) |
| xdg_directories | 1.1.0 | transitive | BSD-3-Clause | [pub.dev](https://pub.dev/packages/xdg_directories/versions/1.1.0) |
| xml | 7.1.0 | transitive | MIT | [pub.dev](https://pub.dev/packages/xml/versions/7.1.0) |
| yaml | 3.1.4 | transitive | MIT | [pub.dev](https://pub.dev/packages/yaml/versions/3.1.4) |

## Vendored source

| Component | Version/revision | Use | License | Source |
|---|---|---|---|---|
| OpenGlucose packages (cgm_aidex, cgm_ble, cgm_ble_flutter, cgm_core) | 2dc89d3d5c8c9dd879c5734c84a4a378d7503225 | runtime | MIT | `third_party/openglucose/` (see its LICENSE and NOTICE.md) |

## Native and build components

| Component | Version | Use | License | Source / notes |
|---|---:|---|---|---|
| Flutter / Dart SDK | >=3.50.1 / ^3.14.0 | runtime + build | BSD-3-Clause | Flutter SDK |
| Android Gradle Plugin | 9.3.1 | build | Apache-2.0 | `android/settings.gradle.kts` |
| Kotlin Android plugin | 2.4.20 | build | Apache-2.0 | `android/settings.gradle.kts` |
| Flutter Gradle plugin | 1.0.0 | build | BSD-3-Clause | `android/settings.gradle.kts` |
| Google ML Kit Text Recognition | 16.0.1 | Android runtime | Proprietary — Google ML Kit terms (no SPDX) | `android/app/build.gradle.kts`; verify redistribution terms before binary distribution |
| iOS system frameworks / widget extension | — | iOS runtime | Apple platform terms | No Podfile, Podfile.lock or Package.swift in repo; no third-party iOS pods declared |
| Node.js runtime (server) | 24.x on Render | server runtime | MIT | No `package.json`; server uses only Node built-in modules |

## GitHub Actions (build-time only)

| Action | Version | License |
|---|---:|---|
| actions/checkout | v5 | MIT |
| actions/setup-node | v4 | MIT |
| actions/configure-pages | v5 | MIT |
| actions/upload-pages-artifact | v4 | MIT |
| actions/deploy-pages | v4 | MIT |
| subosito/flutter-action | v2 | MIT |
| gitleaks/gitleaks-action | v2 | MIT (Gitleaks itself MIT; check action terms for organisation use) |

## Fonts and assets

| Asset | License | Notes |
|---|---|---|
| Roboto (`assets/report/roboto-*.ttf`) | Apache-2.0 | License text in `assets/report/roboto_license.txt` |
| Instrument Sans (`site/assets/instrument-sans.woff2`) | OFL-1.1 | License text in `site/assets/instrument-sans-OFL.txt` |
| Alert sounds (`assets/sounds/*.wav`, `android/app/src/main/res/raw/monitor_*.wav`) | UNKNOWN | Origin not documented in repo — confirm author/license before distribution |
| App icons, widget previews, launch images, site/web icons (PNG/ICO) | UNKNOWN | Presumed project artwork; confirm authorship/license and record it here |
| Dexcom intermediate CA certificate (`certs/dexcom_cert1.pem/.der`) | UNKNOWN / vendor material | Public certificate, not a private key; origin and redistribution terms to confirm via Dexcom partner process (see `certs/README.md`) |

## Items to verify

- Alert sounds and artwork: document origin and license (see table above).
- Google ML Kit: confirm current terms allow the intended distribution model alongside GPL-3.0-only app code; proprietary binary components need particular care.
- Dexcom certificate material: confirm redistribution/use rights through the official partner process.
- Before a binary release, include required copyright/attribution notices in the app (for example via Flutter `LicenseRegistry` / `showLicensePage`) and re-run this inventory on the exact release lockfile.
- Permissive licenses (MIT, BSD, Apache-2.0, ISC, Zlib) are generally compatible with GPL-3.0 distribution when their notice conditions are preserved; reciprocal or proprietary components above need explicit review. This is a technical summary, not legal advice.
