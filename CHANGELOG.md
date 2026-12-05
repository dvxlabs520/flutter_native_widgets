## 0.1.0

- Define a counter in pure Dart with `CounterWidgetDefinition`. Set its ID, initial value, type, range, and title.
- Analyze definitions and generate a deterministic JSON intermediate representation and typed Dart controller with the `fnw` CLI. The CLI uses `analyzer` and reports invalid field references, arguments, and ranges.
- Generate Swift sources for WidgetKit and Kotlin sources for Jetpack Glance, with platform-specific setup instructions. See the [generation contract](CONTRACT-0.1.0.md) and [JSON schema](contract/widget-ir.schema.json).
- Persist updates in shared native storage and request widget refreshes through `CounterWidgets` and the Pigeon `CounterHostApi`.
- Try the offline book order example with a sample update from 2/6 to 4/6, local persistence, and optional support for an existing API.
