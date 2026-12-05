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
await const OrderWidgetController().update(4);
```

## Define a counter in Dart

Version 0.1.0 supports an integer counter with an initial value, a range, a title, and an optional display template.

```dart
import 'package:flutter_home_widget_native/flutter_home_widget_native_definition.dart';

const counterWidget = CounterWidgetDefinition(
  id: 'flutter_native_widgets.counter',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 99,
  title: 'Counter',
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
- The controller provides `update`, `increment`, and `read`. It uses `CounterWidgets` and the Pigeon `CounterHostApi` to persist the value in shared native storage and request a refresh. The package works independently of `home_widget`.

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

See the [generation and runtime contract](CONTRACT-0.1.0.md) and the [0.1.0 release plan](PLAN-0.1.0.md).
