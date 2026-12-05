# Flutter Home Widget Native 0.2.0 contract

Additive extension of the [0.1.0 contract](CONTRACT-0.1.0.md), which remains the
base reference. Nothing in 0.1.0 is removed or reinterpreted: existing counters,
channel names, and storage keys keep working unchanged.

## Independent status text

A counter widget carries an optional status text alongside its integer value —
for example `4` with `almost ready`. Both pieces are independent: writing only
the value preserves the stored status, and writing only the status preserves
the stored value.

### Dart definition

`CounterWidgetDefinition` accepts an optional `initialStatus` string literal.
The IR always declares a `status` field of type `string` whose `initial` is the
definition's `initialStatus` (or the empty string). Display templates may
interpolate `{status}` like any other field; widgets whose template never
mentions it reserve no layout space for it.

### Template newline semantics

A real newline in `displayTemplate` divides the rendered node into independent
lines: the first keeps the node style (display), subsequent lines render as
adaptive captions (limited to three lines, scaling down as needed), and a
later line that is a pure reference to an empty string field collapses. This
is template semantics, not an IR schema change.

### Intermediate representation (irVersion 2)

- `irVersion` is `2`. The v2 schema is
  [contract/widget-ir.schema.json](contract/widget-ir.schema.json); the
  historical v1 schema is preserved as
  [contract/widget-ir-0.1.schema.json](contract/widget-ir-0.1.schema.json).
- `storage` gains required `statusKey` and `snapshotKey`, of the form
  `fnw:status:<id>` and `fnw:snapshot:<id>`. The `fnw:` prefix cannot collide
  with any valid widget id (ids are dotted identifier segments), so a widget
  legitimately named e.g. `app.steps__status` keeps its own keys untouched.
  The value key itself is unchanged, so widgets installed by 0.1.0 keep their
  data with no migration.
- `update` names the channel `CounterHostApi.updateState` with arguments
  `['id', 'value', 'status']`.

### Typed updates from Flutter (additive Pigeon surface)

- `update(String id, int value)` and `int? read(String id)` are unchanged.
- `updateState(String id, int? value, String? status)` writes both pieces
  atomically in one channel call and requests a single widget refresh. A null
  piece leaves the stored piece untouched; at least one must be non-null.
- `String? readStatus(String id)` returns the stored status, or null.
- The typed controller exposes `initialStatus`, `update(value, {status})`,
  `updateStatus(text)`, `read()`, and `readStatus()`. `update` without a
  `status` uses the legacy counter channel; with one, the atomic state write.

### CLI

- `fnw create <name>` scaffolds a documented definition and generates from it.
  It never overwrites an existing file without `--force`.
- `fnw doctor` checks the effective host integration per platform and exits
  non-zero with an actionable fix line for every failed check.
