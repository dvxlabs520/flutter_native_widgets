import 'package:analyzer/dart/analysis/utilities.dart';
import 'package:analyzer/dart/ast/ast.dart';
import 'package:analyzer/dart/ast/visitor.dart';
import 'package:analyzer/diagnostic/diagnostic.dart'
    as analyzer
    show Diagnostic;
import 'package:analyzer/source/line_info.dart';

import '../ir/widget_ir.dart';
import 'counter_spec.dart' as spec;
import 'diagnostic.dart';

/// A widget definition found in a declaration file, with its IR built.
final class ExtractedWidget {
  const ExtractedWidget({required this.variableName, required this.ir});

  final String variableName;
  final WidgetIr ir;
}

/// Result of statically reading a declaration file.
final class ExtractionResult {
  ExtractionResult({required this.widgets, required this.diagnostics});

  final List<ExtractedWidget> widgets;
  final List<Diagnostic> diagnostics;

  bool get hasErrors => diagnostics.isNotEmpty;
}

/// Parses [content] and extracts every top-level
/// `const x = CounterWidgetDefinition(...)` declaration without executing
/// user code. Reports field references, unknown parameters and literal
/// mismatches as [Diagnostic]s with source positions.
ExtractionResult extractWidgets(String content, {String path = '<input>'}) {
  final parsed = parseString(
    content: content,
    path: path,
    throwIfDiagnostics: false,
  );
  final unit = parsed.unit;
  final lineInfo = parsed.lineInfo;
  final diagnostics = <Diagnostic>[
    for (final e in parsed.errors) _parseError(e, lineInfo),
  ];
  final widgets = <ExtractedWidget>[];
  final definitionVars = <String>{};

  for (final declaration in unit.declarations) {
    if (declaration is! TopLevelVariableDeclaration) continue;
    for (final variable in declaration.variables.variables) {
      final initializer = variable.initializer;
      if (initializer == null || !_isDefinitionCall(initializer)) continue;
      definitionVars.add(variable.name.lexeme);
      _extractCall(
        initializer,
        variable.name.lexeme,
        lineInfo,
        diagnostics,
        widgets,
      );
    }
  }

  if (definitionVars.isNotEmpty) {
    unit.visitChildren(_FieldRefVisitor(definitionVars, lineInfo, diagnostics));
  }

  return ExtractionResult(widgets: widgets, diagnostics: diagnostics);
}

/// Whether [expression] is a `CounterWidgetDefinition(...)` construction:
/// an [InstanceCreationExpression] (explicit `const`/`new` or const context)
/// or, unresolved, a [MethodInvocation] with that name.
bool _isDefinitionCall(Expression expression) {
  if (expression is InstanceCreationExpression) {
    final type = expression.constructorName.type.toSource();
    return type == spec.definitionTypeName ||
        type.endsWith('.${spec.definitionTypeName}');
  }
  if (expression is MethodInvocation) {
    return expression.methodName.name == spec.definitionTypeName;
  }
  return false;
}

void _extractCall(
  Expression call,
  String variableName,
  LineInfo lineInfo,
  List<Diagnostic> diagnostics,
  List<ExtractedWidget> widgets,
) {
  final args = call is InstanceCreationExpression
      ? call.argumentList.arguments
      : (call as MethodInvocation).argumentList.arguments;

  void at(int offset, int length, String code, String message) {
    final loc = lineInfo.getLocation(offset);
    diagnostics.add(
      Diagnostic(
        code,
        message,
        offset: offset,
        length: length,
        line: loc.lineNumber,
        column: loc.columnNumber,
      ),
    );
  }

  final params = <String, Expression>{};
  for (final arg in args) {
    if (arg is! NamedArgument) {
      at(
        arg.offset,
        arg.length,
        'FNW002',
        'parameters of ${spec.definitionTypeName} are named-only',
      );
      continue;
    }
    final name = arg.name.lexeme;
    if (params.containsKey(name)) {
      at(arg.offset, arg.length, 'FNW002', "duplicated parameter '$name'");
      continue;
    }
    if (!spec.allParams.contains(name)) {
      final valid = (spec.allParams.toList()..sort()).join(', ');
      at(
        arg.name.offset,
        arg.name.length,
        'FNW002',
        "unknown parameter '$name'; valid parameters: $valid",
      );
      continue;
    }
    params[name] = arg.argumentExpression;
  }

  var missingRequired = false;
  for (final required in spec.requiredParams) {
    if (!params.containsKey(required)) {
      missingRequired = true;
      at(
        call.offset,
        call.length,
        'FNW007',
        "missing required parameter '$required'",
      );
    }
  }

  String? stringParam(String name) {
    final e = params[name];
    if (e == null) return null;
    if (e is SimpleStringLiteral) return e.value;
    at(
      e.offset,
      e.length,
      'FNW003',
      "parameter '$name' must be a string literal",
    );
    return null;
  }

  int? intParam(String name) {
    final e = params[name];
    if (e == null) return null;
    if (e is IntegerLiteral) return e.value;
    if (e is PrefixExpression &&
        e.operator.lexeme == '-' &&
        e.operand is IntegerLiteral) {
      return -(e.operand as IntegerLiteral).value!;
    }
    at(
      e.offset,
      e.length,
      'FNW003',
      "parameter '$name' must be an int literal",
    );
    return null;
  }

  final id = stringParam('id');
  final initialValue = intParam('initialValue');
  final min = intParam('min') ?? 0;
  final max = intParam('max') ?? 99;
  final title = stringParam('title') ?? 'Counter';
  final displayTemplate = stringParam('displayTemplate');
  final initialStatus = stringParam('initialStatus');
  var typeOk = params['type'] != null;

  final typeExpr = params['type'];
  if (typeExpr != null) {
    final src = typeExpr.toSource();
    final prefixed =
        typeExpr is PrefixedIdentifier &&
        typeExpr.prefix.name == spec.valueTypeName;
    final accessed =
        typeExpr is PropertyAccess && src.startsWith('${spec.valueTypeName}.');
    if (prefixed || accessed) {
      final member = src.split('.').last;
      if (!spec.valueTypeMembers.contains(member)) {
        typeOk = false;
        at(
          typeExpr.offset,
          typeExpr.length,
          'FNW004',
          "unknown ${spec.valueTypeName} member '$member'; valid members: ${spec.valueTypeMembers.join(', ')}",
        );
      }
    } else {
      typeOk = false;
      at(
        typeExpr.offset,
        typeExpr.length,
        'FNW003',
        "parameter 'type' must be a ${spec.valueTypeName} member, e.g. ${spec.valueTypeName}.integer",
      );
    }
  }

  if (id != null && !spec.widgetIdPattern.hasMatch(id)) {
    final e = params['id']!;
    at(
      e.offset,
      e.length,
      'FNW006',
      "malformed widget id '$id'; expected dotted identifier segments like 'app.counter'",
    );
  }
  if (params.containsKey('min') && params.containsKey('max') && min > max) {
    final e = params['max']!;
    at(e.offset, e.length, 'FNW005', 'min ($min) is greater than max ($max)');
  }
  if (initialValue != null && (initialValue < min || initialValue > max)) {
    final e = params['initialValue']!;
    at(
      e.offset,
      e.length,
      'FNW005',
      'initialValue ($initialValue) is outside the range $min..$max',
    );
  }

  // Check template references at their source positions. The IR validator provides a
  // fallback without position information.
  final templateExpr = params['displayTemplate'];
  if (displayTemplate != null && templateExpr != null) {
    final fields = spec.counterFields;
    final literalSource = templateExpr.toSource();
    for (final match in spec.templateRefPattern.allMatches(displayTemplate)) {
      final ref = match.group(1)!;
      if (fields.contains(ref)) continue;
      // Offset of the reference in the literal. This is exact for literals without
      // unusual escapes.
      final idx = literalSource.indexOf('{$ref}');
      final offset = templateExpr.offset + (idx < 0 ? 0 : idx);
      final loc = lineInfo.getLocation(offset);
      diagnostics.add(
        Diagnostic(
          'FNW001',
          "template references unknown field '$ref'; declared fields: ${fields.join(', ')}",
          offset: offset,
          length: ref.length + 2,
          line: loc.lineNumber,
          column: loc.columnNumber,
        ),
      );
    }
  }

  if (id == null || initialValue == null || !typeOk || missingRequired) return;

  widgets.add(
    ExtractedWidget(
      variableName: variableName,
      ir: WidgetIr.counter(
        id: id,
        displayName: title,
        initialValue: initialValue,
        min: min,
        max: max,
        displayTemplate: displayTemplate,
        initialStatus: initialStatus,
      ),
    ),
  );
}

/// Reports reads of getters that a definition object does not declare —
/// `definition.foo` — as FNW001, naming the field and the valid names.
final class _FieldRefVisitor extends GeneralizingAstVisitor<void> {
  _FieldRefVisitor(this.definitionVars, this.lineInfo, this.diagnostics);

  final Set<String> definitionVars;
  final LineInfo lineInfo;
  final List<Diagnostic> diagnostics;

  @override
  void visitPrefixedIdentifier(PrefixedIdentifier node) {
    if (definitionVars.contains(node.prefix.name) &&
        !spec.definitionFields.contains(node.identifier.name)) {
      final loc = lineInfo.getLocation(node.identifier.offset);
      final valid = (spec.definitionFields.toList()..sort()).join(', ');
      diagnostics.add(
        Diagnostic(
          'FNW001',
          "reference to unknown field '${node.identifier.name}': ${spec.definitionTypeName} "
              "'${node.prefix.name}' exposes no such getter; valid fields: $valid",
          offset: node.identifier.offset,
          length: node.identifier.length,
          line: loc.lineNumber,
          column: loc.columnNumber,
        ),
      );
    }
    super.visitPrefixedIdentifier(node);
  }
}

Diagnostic _parseError(analyzer.Diagnostic e, LineInfo lineInfo) {
  final loc = lineInfo.getLocation(e.offset);
  return Diagnostic(
    'FNW000',
    e.message,
    offset: e.offset,
    length: e.length,
    line: loc.lineNumber,
    column: loc.columnNumber,
  );
}
