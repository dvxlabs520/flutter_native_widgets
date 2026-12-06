# Flutter Native Widgets examples

To try a widget with data included in the app, start with the [offline book order demo](order/README.md).

## Counter example

The example uses the package’s root manifest. The host script copies these files into a temporary Flutter app outside the repository to analyze, build, and test them.

| Path | Contents |
|---|---|
| `lib/counter_widget_definition.dart` | Counter definition |
| `lib/main.dart` | Example app that uses the generated typed controller |
| `lib/generated/` | Intermediate representation, controller, and native output from `fnw generate` |
| `test/widget_test.dart` | Widget test template with relative imports for reuse in the host |
| `integration_test/` | Native bridge integration test template |
| `android/` and `ios/` | Reference Glance and WidgetKit projects |

Run from the repository root.

```bash
tool/reproduce_host.sh           # Create, analyze, and test the temporary host.
tool/reproduce_host.sh --build   # Also build with the available platform tools.
```

Add the widget to the home screen and increment the counter twice. It should show 0, then 1, then 2. Close and reopen the app to confirm that the value persists.
