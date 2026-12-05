# Flutter Native Widgets 0.1.0 release plan

Generate a home screen counter for WidgetKit on iOS and Jetpack Glance on Android from one Dart definition. The Flutter example updates the counter through a typed API. Each widget reads the last value from native storage when the app is closed.

The proposed release uses one Flutter package and a single root `pubspec.yaml`. The initial review also found manifests under `example/` and `qa/`.

## Milestones

| Milestone | Owner | Depends on | Acceptance criteria |
|---|---|---|---|
| 1. Agree on the contract | Project lead, Flutter/Dart, native integration, and QA | — | Specify the ID, initial value, type, range, update call, and diagnostics. Share valid and invalid examples with expected results. |
| 2. Generate the counter | Flutter/Dart | 1 | Generate WidgetKit and Glance sources and the update API. Identical inputs produce identical files. Invalid input identifies the field and the cause. |
| 3. Connect storage and refresh | Native integration | 1 to start, 2 to integrate | Share the value through an iOS App Group and read the app’s stored value from the Android Glance receiver. Persist before requesting a refresh and build both targets with the generated sources. |
| 4. Integrate the example app | Flutter/Dart and native integration | 2 and 3 | Call the typed API from a Flutter action. Document generation, builds, widget installation, and repeatable checks on each platform. |
| 5. Accept the release | QA executes, project lead reviews | 4 | Record platform results and link evidence to the revision tested. Sign off when both platforms pass all cases. |

Flutter/Dart maintains the definition, generator, and templates. Native integration validates those templates in host projects and maintains the storage and refresh bridge. QA can prepare cases from milestone 1.

In milestone 4, integrate the example under the root manifest and retain both QA fixtures. Create any host that needs its own manifest in a temporary directory outside the repository. In milestone 5, verify that the release tree has one root manifest, that the example runs, and that both fixtures produce the expected results.

At planning time, `xcodebuild -version` worked with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`, and `adb version` worked from the Android SDK. Build and runtime verification were scheduled for later milestones.

## Acceptance test

Run the same sequence on iOS and Android.

1. Generate from the example Dart definition and build the app and widget. Record the commands and revision.
2. With the example’s storage empty, add the widget to the home screen. Expect **0**.
3. Increment in Flutter and return to the home screen. Expect **1** after the system refreshes. Repeat and check for **2**. Record both the call result and the visible value.
4. Close the app. Read native storage and verify **2**. Request a fresh widget read with Flutter closed and confirm that it displays **2**. This checks persistence independently of a cached home screen image.
5. Run the generator with the agreed invalid input. Capture the diagnostic, including the field and cause. Send an incorrectly typed value in a native bridge test. Verify that the bridge rejects it and storage still contains **2**.

For each platform, record the device or simulator, OS version, step results, screenshots of transitions, and evidence of the native read. Provide reproduction steps to the milestone owner for any failure.
