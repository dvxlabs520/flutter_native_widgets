## 0.1.0

* Declaración `CounterWidgetDefinition` (Dart puro): id, valor inicial, tipo, rango y título.
* CLI `fnw` (`analyze`, `generate`) sin build_runner: extrae la declaración con `analyzer`, valida referencias a campos (FNW001-FNW008) y emite `*.ir.json` + controlador Dart tipado.
* Contrato 0.1.0 (`CONTRACT-0.1.0.md`, `contract/widget-ir.schema.json`) para los generadores WidgetKit/Glance.
* Runtime `CounterWidgets` sobre pigeon `CounterHostApi` (persistencia nativa + refresco).
