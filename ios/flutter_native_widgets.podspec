#
# Podspec de distribución de flutter_native_widgets.
# La versión, la descripción y la URL se derivan del pubspec del paquete:
# una sola fuente de verdad, sin datos duplicados ni inventados.
# Validar con `pod lib lint flutter_native_widgets.podspec` antes de publicar.
#
require 'yaml'

pubspec = YAML.load_file(File.join(__dir__, '..', 'pubspec.yaml'))
raise 'pubspec.yaml sin version' unless pubspec['version']
raise 'pubspec.yaml sin repository' unless pubspec['repository']

Pod::Spec.new do |s|
  s.name             = 'flutter_native_widgets'
  s.version          = pubspec['version']
  s.summary          = 'Widgets nativos de pantalla de inicio declarados en Dart.'
  s.description      = pubspec['description']
  s.homepage         = pubspec['repository']
  s.license          = { :type => 'MIT', :file => '../LICENSE' }
  s.author           = { 'Flutter Native Widgets contributors' => pubspec['repository'] }
  s.source           = { :path => '.' }
  s.source_files = 'flutter_native_widgets/Sources/flutter_native_widgets/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  # El plugin usa UserDefaults (API de motivo requerido) para persistir el
  # valor del widget en el App Group compartido con la extensión WidgetKit.
  s.resource_bundles = {'flutter_native_widgets_privacy' => ['flutter_native_widgets/Sources/flutter_native_widgets/PrivacyInfo.xcprivacy']}
end
