# Flutter Native Widgets 0.1.0 QA

The fixtures and end-to-end checks cover the [release acceptance criteria](../PLAN-0.1.0.md).

| File | Purpose |
|---|---|
| `definition_api/native_widget_definition.dart` | Reference contract for the ID, initial value, type, range, and update API |
| `definitions/counter_valid.dart` | Valid counter declaration |
| `definitions/counter_invalid_missing_field.dart` | Invalid reference to the nonexistent field `valorActual` |
| `run_definition_checks.sh` | Checks analysis results for both fixtures |
| [WidgetKit test](e2e/ios_widgetkit_counter.md) | iOS counter acceptance |
| [Glance test](e2e/android_glance_counter.md) | Android counter acceptance |

## Run the definition checks

```bash
cd qa
./run_definition_checks.sh
```

QA fixtures use the root package manifest. The invalid fixture is excluded from global analysis in `analysis_options.yaml`. The script analyzes it explicitly and expects `undefined_getter` to name `valorActual`. The valid fixture must pass analysis.

## Check the home screen widget

Follow the platform guides to check the initial value, the transitions from 0 to 1 to 2, persistence after restarting the app, invalid field diagnostics, and rejection of an incorrectly typed native update. A fresh native read distinguishes persisted data from a cached screenshot.

## Verification environment

The definition checks passed on December 5, 2026 with Flutter 3.50.1. On the verification Mac, Xcode was installed under `/Applications/Xcode.app` and the Android SDK under `~/Library/Android/sdk`. Gradle requires JDK 17 or later. A portable JDK 21 was available through `JAVA_HOME`. Run `tool/reproduce_host.sh --build` to build the Android APK and the iOS Simulator app with its embedded extension.
