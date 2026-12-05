# flutter_home_widget_native

Generate native home screen counters for iOS (WidgetKit) and Android (Jetpack Glance) from one Dart definition. Flutter updates the counter through a typed controller. The widget can read the last saved value even when the app is closed.

## Installation

From your Flutter app directory, run

```bash
flutter pub add flutter_home_widget_native
```

## Try the offline book order demo

The demo includes an order for six books. Install the demo APK, open the app once, and add the order widget from your phone’s widget picker. On a fresh installation, two books are ready. Tap the **4/6** sample update button in the app and return to the home screen. The same widget should now show **4/6**.

To run the example from source, connect your device and run these commands from the repository root with Flutter and the platform build tools installed.

```bash
order_host="$(mktemp -d)/fnw_order_host"
tool/reproduce_host.sh --example=order "$order_host"
cd "$order_host"
flutter run
```

When your own app receives an order update, pass the new total to the generated controller. It saves the value on the device and requests a widget refresh. See the [book order example](example/order/README.md).

```dart
const order = OrderWidgetController();
await order.update(4, status: 'Almost ready');
await order.updateStatus('Ready for pickup'); // The count stays at 4.
```

## Create a widget in one step

`fnw create` writes a documented definition and generates the controller and native sources from it. It never overwrites an existing file unless you pass `--force`, so your edits are safe.

```bash
dart run flutter_home_widget_native:fnw create steps --id com.example.steps --title Steps
```

## Define a counter in Dart

The counter widget supports an integer value with a range, a title, an optional display template, and an independent status text (0.2.0). The status is persisted next to the value: updating only the number keeps the stored status, and `updateStatus` keeps the number. Interpolate both in the template as `{value}` and `{status}`.

```dart
import 'package:flutter_home_widget_native/flutter_home_widget_native_definition.dart';

const counterWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
  title: 'Counter',
  displayTemplate: '{value}\n{status}',
  initialStatus: 'ready',
);
```

Run the package CLI from your Flutter app. Replace the App Group and Android application ID with your app’s identifiers.

```bash
dart run flutter_home_widget_native:fnw analyze lib/counter_widget_definition.dart
dart run flutter_home_widget_native:fnw generate lib/counter_widget_definition.dart \
  --app-group group.com.example.myapp --android-package com.example.myapp
```

- `analyze` checks field references, arguments, literals, and ranges. Diagnostics identify the source file, line, and column.
- `generate` writes the intermediate representation (`<base>.ir.json`), a typed Dart controller (`<base>_controller.dart`), and Swift and Kotlin sources under `lib/generated/native/`. Identical inputs produce identical output. The CLI runs without `build_runner`.
- `doctor` verifies the effective integration of the host app — manifest receivers, Glance dependency, Xcode extension target, and App Group entitlements — printing an actionable fix for every failed check and exiting non-zero until the wiring is complete. Run `dart run flutter_home_widget_native:fnw doctor` from the app root.
- The controller provides `update(value, {status})`, `updateStatus`, `increment`, `read`, and `readStatus`. Writing value and status together is atomic: one channel call, one widget refresh. It uses `CounterWidgets` and the Pigeon `CounterHostApi` to persist the state in shared native storage and request a refresh. The package works independently of `home_widget`.

Follow the [integration guide](INTEGRATING.md) to add the package to your app and register the widget on each platform. When working in this repository, use `dart run bin/fnw.dart` with `example/lib/counter_widget_definition.dart`.

## Build the counter example

```bash
tool/reproduce_host.sh           # Create, analyze, and test a temporary Flutter host.
tool/reproduce_host.sh --build   # Also build for Android and the iOS Simulator where available.
```

Android builds require the Android SDK and JDK 17 or later. The iOS setup uses Xcode and the `xcodeproj` and `plist` Ruby gems to add the WidgetKit extension. The build checks that the app embeds the extension.

The script creates a temporary host outside the repository, copies the example, runs `fnw generate`, integrates the generated native sources, resolves dependencies, analyzes the app, and runs its tests. See the [QA guides](qa/README.md) for home screen checks.

## Repository layout

| Path | Contents |
|---|---|
| `lib/` | Public Dart API, widget definitions, compiler, intermediate representation, and Pigeon runtime |
| `bin/fnw.dart` | Command-line interface |
| `example/lib/` | Counter definition, example app, and generated files |
| `example/android/` and `example/ios/` | Reference native host projects |
| `qa/` | Definition checks and end-to-end test guides |
| `tool/reproduce_host.sh` | Temporary host setup and build script |
| `contract/` | JSON schema for the intermediate representation |

See the [generation and runtime contract](CONTRACT-0.2.0.md), built additively on the historical [0.1.0 contract](CONTRACT-0.1.0.md), and the [0.1.0 release plan](PLAN-0.1.0.md).
