# Android acceptance test for the Glance counter

Use the same sequence as the [iOS test](ios_widgetkit_counter.md) for milestone 5 of the [release plan](../../PLAN-0.1.0.md).

## Setup

Use the Android SDK and a physical test phone. Build the Flutter example with the generated Glance receiver for `qa/definitions/counter_valid.dart`. Record the generation and build commands, tested revision, device, and Android version. Replace `PACKAGE` and `FILE` below with the debug app’s package name and preferences filename.

## 1. Initial value and layout

1. On a test installation, clear app data with `adb shell pm clear PACKAGE`.
2. Add the widget to the home screen. Expect **0**, the definition’s initial value.
3. Capture it at the launcher’s initial size. Record the launcher and grid size. Check that the number and the counter label are readable at normal size, including the bottoms of letters.
4. Repeat at the smallest supported size if it differs. Clipping, overlapping text, or an unreadable label fails the visual check. Compare fixes on the same launcher and at the same size.

## 2. Updates from 0 to 1 to 2

Open Flutter, tap the increment control, and return to the home screen. Expect **1** after Glance refreshes. Repeat and expect **2**. Record the update call result and capture the widget at each transition.

## 3. Persistence

1. Stop the app with `adb shell am force-stop PACKAGE`.
2. Read the stored value from the debuggable app’s preferences with `adb shell run-as PACKAGE cat /data/data/PACKAGE/shared_prefs/FILE.xml`. Expect **2**.
3. Request a fresh widget read while Flutter is closed. Expect **2** after the refresh.
4. Reopen the app and return to the home screen. Verify that the widget still displays **2**.
5. Optionally restart the phone and repeat the native and widget reads.

## 4. Invalid definition

Run the generator with `qa/definitions/counter_invalid_missing_field.dart`. Capture the full diagnostic and verify that it identifies `valorActual` and explains the invalid reference.

## 5. Incorrect native type

Send a string to the native update bridge. Verify that it rejects the value and native storage still contains **2**. Record both results.

Record each step’s outcome, the screenshots, and evidence of the native read. Include reproduction steps for failures.
