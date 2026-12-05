## 0.1.0

* Declaración `CounterWidgetDefinition` (Dart puro): id, valor inicial, tipo, rango y título.
* CLI `fnw` (`analyze`, `generate`) sin build_runner: extrae la declaración con `analyzer`, valida referencias a campos (FNW001-FNW008) y emite `*.ir.json` + controlador Dart tipado.
* Contrato 0.1.0 (`CONTRACT-0.1.0.md`, `contract/widget-ir.schema.json`) para los generadores WidgetKit/Glance.
* Runtime `CounterWidgets` sobre pigeon `CounterHostApi` (persistencia nativa + refresco).
* Generación de fuentes Swift para WidgetKit y Kotlin para Jetpack Glance, con instrucciones para integrarlas en la app.
* Ejemplo de pedido con actualización de 2/6 a 4/6 y persistencia local. La demo incluye los datos y permite conectar una API propia de forma opcional.
