# Add Flutter Native Widgets to your app

This walkthrough was verified on December 5, 2026 with a separate app created by `flutter create`. The Android debug APK built successfully, and the iOS Simulator build included the WidgetKit extension.

## 1. Add the dependency

Run `flutter pub add flutter_home_widget_native` from your app directory to install the package from pub.dev.

For a local checkout, set the path in your app’s `pubspec.yaml`.

```yaml
dependencies:
  flutter_home_widget_native:
    path: /path/to/flutter_native_widgets
```

Run `flutter pub get` from the app root.

## 2. Define a widget

Create `lib/steps_widget_definition.dart`.

```dart
import 'package:flutter_home_widget_native/flutter_home_widget_native_definition.dart';

const stepsWidget = CounterWidgetDefinition(
  id: 'com.example.myapp.steps',
  initialValue: 0,
  type: CounterValueType.integer,
  min: 0,
  max: 20000,
  title: 'Steps today',
  displayTemplate: '{value} steps',
);
```

Omit `displayTemplate` to display the number by itself.

## 3. Analyze and generate

Run the package executable from the app root. Replace the sample identifiers with the iOS App Group shared by your app and extension and the `applicationId` of your Android app.

```bash
dart run flutter_home_widget_native:fnw analyze lib/steps_widget_definition.dart
dart run flutter_home_widget_native:fnw generate lib/steps_widget_definition.dart \
  --app-group group.com.example.myapp \
  --android-package com.example.myapp
```

The CLI prints the effective configuration and warns when you use the defaults. It writes `steps.ir.json` and `steps_controller.dart` in `lib/generated/`. Each platform directory under `lib/generated/native/` contains native sources and an `INTEGRATION.md` guide. The same definition and configuration produce identical files.

## 4. Update the widget from Flutter

Import the generated controller and call it from an asynchronous function.

```dart
import 'generated/steps_controller.dart';

Future<int?> updateSteps() async {
  const controller = StepsWidgetController();
  await controller.increment(500);
  await controller.update(4200);
  return controller.read();
}
```

Both writes persist the value in shared native storage before requesting a widget refresh. A value outside the configured range raises a `RangeError` before reaching the platform.

## 5. Register the Android widget

Copy the generated Kotlin sources and resources into the app module.

```bash
cp -r lib/generated/native/android/app/src/main/kotlin/* android/app/src/main/kotlin/
cp -r lib/generated/native/android/app/src/main/res/* android/app/src/main/res/
```

1. Copy the contents of `AndroidManifest.snippet.xml` from the generated Android directory into the `<application>` element in `android/app/src/main/AndroidManifest.xml`.
2. In the `plugins` block of `android/settings.gradle.kts`, declare `org.jetbrains.kotlin.plugin.compose` with the same version as `org.jetbrains.kotlin.android`. For example, if Kotlin is 2.4.20, use `id("org.jetbrains.kotlin.plugin.compose") version "2.4.20" apply false`.
3. In `android/app/build.gradle.kts`, add `id("org.jetbrains.kotlin.plugin.compose")` to `plugins` and `implementation("androidx.glance:glance-appwidget:1.1.1")` to `dependencies`. Create the `dependencies` block if necessary. Glance needs the Compose compiler to render the widget at runtime.
4. Run `flutter build apk --debug`. The APK is written to `build/app/outputs/flutter-apk/app-debug.apk`.

## 6. Register the iOS extension

For a standard Flutter app with a new extension, copy the generated folder and run the project's setup script. Substitute the path to your package checkout.

```bash
cp -r lib/generated/native/ios/StepsWidget ios/
ruby /path/to/flutter_native_widgets/tool/ios_wire_widget_extension.rb \
  ios StepsWidget group.com.example.myapp
```

The script requires the `xcodeproj` and `plist` Ruby gems and can be run again. It adds the extension target to `Runner.xcodeproj`, sets `FlutterNativeWidgetsAppGroup` and `FlutterNativeWidgetsWidgetKind` in the app’s `Info.plist`, configures App Group entitlements for both targets, and places **Embed App Extensions** before **Thin Binary**.

For an existing custom extension or per-configuration signing entitlements, follow `lib/generated/native/ios/INTEGRATION.md` to merge resources and preserve your settings. Both targets must use the same App Group. Register the group in your Apple developer account for distribution.

Build the app and check for the embedded extension.

```bash
flutter build ios --simulator --no-codesign
ls build/ios/Debug-iphonesimulator/Runner.app/PlugIns/StepsWidget.appex
```

## 7. Check the result

Run `flutter analyze` in your app, then verify the whole wiring with the package checker:

```bash
dart run flutter_home_widget_native:fnw doctor
```

For an iOS-only check, run `dart run flutter_home_widget_native:fnw doctor --platform ios`. If you customize the App Group after generation, use the same group in the installed widget's Swift source, Runner's `Info.plist`, and the entitlements used by both targets in each build configuration.

`doctor` prints `[ok]` or `[fail]` per check with the exact fix for each failure — manifest receiver, Glance dependency, extension target, App Group — and exits non-zero until everything passes. Add the widget from the system widget picker, update the value from Flutter, and check the home screen after the system refreshes it. Close the app and verify that the widget still displays the stored value.

Definition errors block generation. For example, an unknown field in `displayTemplate` produces `FNW001` at its source position. The CLI writes generated files next to the definition under `generated/`. Registering the widget also requires the Android and Xcode project changes above.
