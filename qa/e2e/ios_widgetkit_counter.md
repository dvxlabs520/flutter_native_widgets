# iOS acceptance test for the WidgetKit counter

Use the same sequence as the [Android test](android_glance_counter.md) for milestone 5 of the [release plan](../../PLAN-0.1.0.md).

## Setup

Use a Mac with Xcode and an iOS device or simulator. Build the Flutter example with the WidgetKit extension generated from `qa/definitions/counter_valid.dart`. Configure both targets with the same App Group, such as `group.flutter_native_widgets`. Record the generation and build commands, tested revision, device, and iOS version.

## 1. Initial value

Start with the test App Group’s storage empty. Add the widget to the home screen and verify that it displays **0**, the definition’s initial value. Record the date and device with the screenshot.

## 2. Updates from 0 to 1 to 2

Open Flutter, tap the increment control, and return to the home screen. Expect **1** when the system refreshes the widget. Repeat and expect **2**. Record the update call result and capture the widget at each transition.

## 3. Persistence

1. Terminate the app process.
2. Confirm that the App Group store contains **2**. Read the preferences plist in the simulated device’s `Containers/Shared/AppGroup/` container, or read the value from a Swift test target.
3. With Flutter closed, request a fresh widget read through a system refresh or `WidgetCenter.reloadTimelines`. Expect **2** after the refresh. This check rules out a cached home screen image.
4. Reopen the app and return to the home screen. The widget should still display **2**.
5. Optionally restart the device or simulator and repeat both reads.

## 4. Invalid definition

Run the generator with `qa/definitions/counter_invalid_missing_field.dart`. Capture the full diagnostic and verify that it names `valorActual` and explains the invalid reference.

## 5. Incorrect native type

Send an incorrectly typed value, such as a string, to the native update bridge. Verify that it rejects the value and native storage still contains **2**. Record both results.

Record each step’s outcome, the screenshots, and evidence of the native read. Include reproduction steps for failures.
