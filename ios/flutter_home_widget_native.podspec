# Read the version, description, and repository URL from the root pubspec. Validate
# the distribution metadata with pod lib lint flutter_home_widget_native.podspec.
require 'yaml'

pubspec = YAML.load_file(File.join(__dir__, '..', 'pubspec.yaml'))
raise 'pubspec.yaml sin version' unless pubspec['version']
raise 'pubspec.yaml sin repository' unless pubspec['repository']

Pod::Spec.new do |s|
  s.name             = 'flutter_home_widget_native'
  s.version          = pubspec['version']
  s.summary          = 'Widgets nativos de pantalla de inicio declarados en Dart.'
  s.description      = pubspec['description']
  s.homepage         = pubspec['repository']
  s.license          = { :type => 'MIT', :file => '../LICENSE' }
  s.author           = { 'Flutter Native Widgets contributors' => pubspec['repository'] }
  s.source           = { :path => '.' }
  s.source_files = 'flutter_home_widget_native/Sources/flutter_home_widget_native/**/*'
  s.dependency 'Flutter'
  s.platform = :ios, '15.0'

  # Flutter.framework does not contain a i386 slice.
  s.pod_target_xcconfig = { 'DEFINES_MODULE' => 'YES', 'EXCLUDED_ARCHS[sdk=iphonesimulator*]' => 'i386' }
  s.swift_version = '5.0'

  # The plugin uses UserDefaults in the App Group shared with the WidgetKit
  # extension.
  s.resource_bundles = {'flutter_home_widget_native_privacy' => ['flutter_home_widget_native/Sources/flutter_home_widget_native/PrivacyInfo.xcprivacy']}
end
