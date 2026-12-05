import '../ir/widget_ir.dart';
import 'counter_spec.dart' as spec;
import 'diagnostic.dart';

/// Node types the 0.1.0 IR layout understands.
const _knownNodeTypes = {
  'column',
  'row',
  'text',
  'button',
  'spacer',
  'padding',
};

final _fieldNamePattern = RegExp(r'^[A-Za-z_]\w*$');
final _templateRefPattern = RegExp(r'\{([A-Za-z_]\w*)\}');

/// Validates a [WidgetIr] independently of how it was built (extracted from
/// a declaration file or constructed at runtime). Returns diagnostics with
/// no source positions; callers that have them (the extractor) report those
/// instead for AST-level problems.
List<Diagnostic> validateIr(WidgetIr ir) {
  final diagnostics = <Diagnostic>[];
  final names = <String>{};

  if (ir.id.isEmpty || !spec.widgetIdPattern.hasMatch(ir.id)) {
    diagnostics.add(
      Diagnostic(
        'FNW006',
        "malformed widget id '${ir.id}'; expected dotted identifier segments",
      ),
    );
  }
  for (final field in ir.fields) {
    if (!_fieldNamePattern.hasMatch(field.name)) {
      diagnostics.add(
        Diagnostic(
          'FNW003',
          "field name '${field.name}' is not a valid identifier",
        ),
      );
    }
    if (!names.add(field.name)) {
      diagnostics.add(Diagnostic('FNW002', "duplicated field '${field.name}'"));
    }
    if (field.min != null && field.max != null && field.min! > field.max!) {
      diagnostics.add(
        Diagnostic(
          'FNW005',
          "field '${field.name}': min (${field.min}) is greater than max (${field.max})",
        ),
      );
    }
    final initial = field.initial;
    if (initial is int && field.min != null && initial < field.min! ||
        initial is int && field.max != null && initial > field.max!) {
      diagnostics.add(
        Diagnostic(
          'FNW005',
          "field '${field.name}': initial value $initial is outside ${field.min}..${field.max}",
        ),
      );
    }
  }

  void checkNode(IrNode node, String path) {
    if (!_knownNodeTypes.contains(node.type)) {
      diagnostics.add(
        Diagnostic(
          'FNW008',
          "unknown layout node type '${node.type}' at $path",
        ),
      );
    }
    final refs = <String>{...node.refs};
    final bind = node.props['bind'];
    if (bind is String) refs.add(bind);
    final template = node.props['template'];
    if (template is String) {
      refs.addAll(
        _templateRefPattern.allMatches(template).map((m) => m.group(1)!),
      );
    }
    if (node.type == 'text' &&
        bind == null &&
        template == null &&
        node.props['text'] == null) {
      diagnostics.add(
        Diagnostic(
          'FNW008',
          "text node at $path needs 'bind', 'template' or 'text'",
        ),
      );
    }
    for (final ref in refs) {
      if (!names.contains(ref)) {
        diagnostics.add(
          Diagnostic(
            'FNW001',
            "layout at $path references unknown field '$ref'; declared fields: ${(names.toList()..sort()).join(', ')}",
          ),
        );
      }
    }
    for (var i = 0; i < node.children.length; i++) {
      checkNode(node.children[i], '$path/${node.type}[$i]');
    }
  }

  checkNode(ir.layout, 'layout');

  // Contract checks for irVersion 2 (CONTRACT-0.2.0.md): storage keys belong to
  // the widget id, the status field is a string, and the update channel is the
  // atomic state write.
  if (WidgetIr.version >= 2) {
    final storage = ir.storage;
    final expectedStatus = 'fnw:status:${ir.id}';
    if (storage['statusKey'] != expectedStatus) {
      diagnostics.add(
        Diagnostic(
          'FNW009',
          "storage.statusKey must be '$expectedStatus' for widget '${ir.id}'",
        ),
      );
    }
    final expectedSnapshot = 'fnw:snapshot:${ir.id}';
    if (storage['snapshotKey'] != expectedSnapshot) {
      diagnostics.add(
        Diagnostic(
          'FNW009',
          "storage.snapshotKey must be '$expectedSnapshot' for widget '${ir.id}'",
        ),
      );
    }
    if (storage['key'] != ir.id) {
      diagnostics.add(
        Diagnostic(
          'FNW009',
          "storage.key must be the widget id '${ir.id}'",
        ),
      );
    }
    final update = ir.update;
    if (update['channel'] != 'CounterHostApi.updateState' ||
        (update['arguments'] as List?)?.join(',') != 'id,value,status') {
      diagnostics.add(
        Diagnostic(
          'FNW009',
          "irVersion 2 update channel must be CounterHostApi.updateState with arguments [id, value, status]",
        ),
      );
    }
    final statusFields = ir.fields.where((f) => f.name == 'status');
    if (statusFields.isNotEmpty &&
        statusFields.first.type != IrFieldType.text) {
      diagnostics.add(
        Diagnostic('FNW009', "field 'status' must be of type string"),
      );
    }
  }
  return diagnostics;
}
