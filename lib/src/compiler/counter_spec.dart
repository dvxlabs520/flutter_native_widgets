/// Static mirror of `CounterWidgetDefinition`'s public shape.
///
/// The Dart class is the source of truth for `dart analyze`; this table lets
/// the `fnw` compiler check declaration files without resolving them. Keep
/// both in sync when fields are added.
library;

/// The declaration constructor the extractor looks for.
const definitionTypeName = 'CounterWidgetDefinition';

/// The enum that types `CounterWidgetDefinition.type`, and its members.
const valueTypeName = 'CounterValueType';
const valueTypeMembers = {'integer'};

/// Getters a definition object exposes. A read of any other name is FNW001.
const definitionFields = {
  'id',
  'initialValue',
  'type',
  'min',
  'max',
  'title',
  'displayTemplate',
};

/// Constructor parameters that have no default and must be present.
const requiredParams = {'id', 'initialValue', 'type'};

/// Constructor parameters that may be omitted.
const optionalParams = {'min', 'max', 'title', 'displayTemplate', 'initialStatus'};

const allParams = {...requiredParams, ...optionalParams};

/// Expected literal kind per parameter.
enum LiteralKind { stringLiteral, intLiteral, enumMember }

const paramKinds = {
  'id': LiteralKind.stringLiteral,
  'initialValue': LiteralKind.intLiteral,
  'type': LiteralKind.enumMember,
  'min': LiteralKind.intLiteral,
  'max': LiteralKind.intLiteral,
  'title': LiteralKind.stringLiteral,
  'displayTemplate': LiteralKind.stringLiteral,
  'initialStatus': LiteralKind.stringLiteral,
};

/// Pattern for a widget id: dotted identifier segments, e.g.
/// `flutter_native_widgets.counter`.
final widgetIdPattern = RegExp(r'^[A-Za-z_]\w*(\.[A-Za-z_]\w*)+$');

/// Fields a counter widget exposes to template interpolation.
const counterFields = {'value', 'status'};

/// `{field}` references inside a display template.
final templateRefPattern = RegExp(r'\{([A-Za-z_]\w*)\}');
