# Integración iOS — CounterWidget

Generado por flutter_native_widgets fnw. Widget: `flutter_native_widgets.counter`.

1. Copia la carpeta `CounterWidget/` dentro de `ios/` de tu proyecto Flutter
   (junto a `Runner/`).
2. En un proyecto con la configuración estándar de Flutter, ejecuta desde
   la raíz de la app (ajusta la ruta al paquete):

   ```bash
   ruby /ruta/a/flutter_native_widgets/tool/ios_wire_widget_extension.rb ios CounterWidget group.flutter_native_widgets
   ```

   El script requiere las gemas `xcodeproj` y `plist`. Si ya tienes una
   extensión propia o ajustes de firma por configuración, integra los archivos
   en Xcode conservando tus recursos, permisos y ajustes de firma. Para crear
   un target, usa File > New > Target > Widget Extension.
3. Activa la capability App Groups con el identificador `group.flutter_native_widgets` en el
   target de la app y en el de la extensión. Los entitlements generados
   (`CounterWidget.entitlements` y `App.entitlements`) ya lo declaran.
4. En el `Info.plist` de la app (Runner) añade:
   - `FlutterNativeWidgetsAppGroup` = `group.flutter_native_widgets`
   - `FlutterNativeWidgetsWidgetKind` = `CounterWidget`
5. Incluye `PrivacyInfo.xcprivacy` como recurso del target de la extensión:
   la extensión lee UserDefaults del App Group —API de motivo requerido— y
   debe declararlo ella misma (motivo 1C8F.1). Los manifiestos de privacidad
   son por destino y Apple los fusiona en el informe: NO sustituyas el de la
   app ni el del plugin. Si tu extensión ya tenía uno propio, conserva sus
   motivos y añade `NSPrivacyAccessedAPICategoryUserDefaults` con 1C8F.1.
6. En Build Phases del target de la app, la fase "Embed App Extensions"
   debe ir ANTES de "Thin Binary" (script de Flutter).
7. El valor se persiste con `CounterHostApi.update` (plugin
   flutter_native_widgets) antes de solicitar el refresco; la extensión lo
   lee del App Group aunque la app esté cerrada.
