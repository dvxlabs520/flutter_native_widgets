## 0.2.0

- Create a widget definition and generate its controller and native sources with `fnw create`. Run `fnw doctor --platform ios` to check the host app's integration and see how to fix missing configuration.
- Display a status message with `{status}` in a widget template. Use the generated controller's `updateStatus(text)` to change just the message, or `update(value, status: text)` to send both values together.
- Try both updates in the offline order example. The order can advance from 2/6 to 4/6, then change its pickup message while keeping the count at 4/6.

## 0.1.0

- Define a counter in pure Dart with `CounterWidgetDefinition`. Set its ID, initial value, type, range, and title.
- Analyze definitions and generate a deterministic JSON intermediate representation and typed Dart controller with the `fnw` CLI. The CLI uses `analyzer` and reports invalid field references, arguments, and ranges.
- Generate Swift sources for WidgetKit and Kotlin sources for Jetpack Glance, with platform-specific setup instructions. See the [generation contract](CONTRACT-0.1.0.md) and [0.1.0 JSON schema](contract/widget-ir-0.1.schema.json).
- Persist updates in shared native storage and request widget refreshes through `CounterWidgets` and the Pigeon `CounterHostApi`.
- Try the offline book order example with a sample update from 2/6 to 4/6, local persistence, and optional support for an existing API.
