/// Intermediate representation (IR) of a widget declaration.
///
/// The IR is the contract handed to the native generators (WidgetKit/Swift
/// and Glance/Kotlin). It is pure Dart: no Flutter and no compiler imports,
/// so both the DSL and the runtime can build it. The serialized form is
/// specified by contract/widget-ir.schema.json, CONTRACT-0.1.0.md and its
/// additive extension CONTRACT-0.2.0.md.
library;

/// JSON scalar type names used by [IrField.type].
abstract final class IrFieldType {
  static const String integer = 'int';
  static const String decimal = 'double';
  static const String text = 'string';
  static const String flag = 'bool';
}

/// One piece of state a native widget can read.
final class IrField {
  const IrField({
    required this.name,
    required this.type,
    required this.initial,
    this.min,
    this.max,
  });

  final String name;
  final String type;
  final Object initial;
  final int? min;
  final int? max;

  Map<String, Object?> toJson() => {
    'name': name,
    'type': type,
    'initial': initial,
    if (min != null) 'min': min,
    if (max != null) 'max': max,
  };
}

/// A node of the declarative layout tree.
///
/// A node either binds a field (`bind`) or carries static props. Every
/// referenced field name is listed in `refs` so validators and native
/// generators do not need to re-parse templates.
final class IrNode {
  const IrNode({
    required this.type,
    this.props = const {},
    this.refs = const [],
    this.children = const [],
  });

  final String type;
  final Map<String, Object?> props;
  final List<String> refs;
  final List<IrNode> children;

  Map<String, Object?> toJson() => {
    'type': type,
    if (props.isNotEmpty) 'props': props,
    if (refs.isNotEmpty) 'refs': refs,
    if (children.isNotEmpty) 'children': [for (final c in children) c.toJson()],
  };
}

/// The serialized widget declaration consumed by the native generators.
final class WidgetIr {
  const WidgetIr({
    required this.kind,
    required this.id,
    required this.displayName,
    required this.fields,
    required this.layout,
    required this.update,
    required this.storage,
  });

  static const int version = 2;

  /// Widget kind driving the native template family. `counter` in 0.1.0.
  final String kind;
  final String id;
  final String displayName;
  final List<IrField> fields;
  final IrNode layout;

  /// Runtime bridge operation used to push field values, e.g.
  /// `CounterHostApi.update` over the pigeon codec.
  final Map<String, Object?> update;

  /// Where each platform persists the field values.
  final Map<String, Object?> storage;

  /// Fixed counter: one `value` field rendered as a large number over
  /// a caption, updated through the typed runtime bridge.
  factory WidgetIr.counter({
    required String id,
    required String displayName,
    required int initialValue,
    required int min,
    required int max,
    String? displayTemplate,
    String? initialStatus,
  }) {
    final templateRefs = displayTemplate == null
        ? const <String>[]
        : RegExp(r'\{([A-Za-z_]\w*)\}')
              .allMatches(displayTemplate)
              .map((m) => m.group(1)!)
              .toList();
    return WidgetIr(
      kind: 'counter',
      id: id,
      displayName: displayName,
      fields: [
        IrField(
          name: 'value',
          type: IrFieldType.integer,
          initial: initialValue,
          min: min,
          max: max,
        ),
        // Independent status text, persisted in the native key
        // `fnw:status:<id>`. Always declared: templates reference it as
        // `{status}` like any other field; widgets that never mention it
        // reserve no layout space (the template drives the nodes).
        IrField(
          name: 'status',
          type: IrFieldType.text,
          initial: initialStatus ?? '',
        ),
      ],
      layout: IrNode(
        type: 'column',
        children: [
          if (displayTemplate == null)
            const IrNode(
              type: 'text',
              props: {'bind': 'value', 'style': 'display'},
              refs: ['value'],
            )
          else
            IrNode(
              type: 'text',
              props: {'template': displayTemplate, 'style': 'display'},
              refs: templateRefs,
            ),
          IrNode(
            type: 'text',
            props: {'text': displayName, 'style': 'caption'},
          ),
        ],
      ),
      update: const {
        'channel': 'CounterHostApi.updateState',
        'codec': 'pigeon',
        'arguments': ['id', 'value', 'status'],
      },
      storage: {
        'key': id,
        'ios': const {'container': 'appGroupUserDefaults'},
        'android': const {'container': 'sharedPreferences'},
        'statusKey': 'fnw:status:$id',
        'snapshotKey': 'fnw:snapshot:$id',
      },
    );
  }

  Map<String, Object?> toJson() => {
    'irVersion': version,
    'kind': kind,
    'id': id,
    'displayName': displayName,
    'fields': [for (final f in fields) f.toJson()],
    'layout': layout.toJson(),
    'update': update,
    'storage': storage,
  };
}
