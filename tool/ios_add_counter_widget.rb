# Añade la extensión WidgetKit "CounterWidget" al Runner.xcodeproj del ejemplo.
# Uso: ruby tool/ios_add_counter_widget.rb
# Reproducible para 0.1.0: configura App Group, target, fases y embed.

require 'xcodeproj'

PROJECT_PATH = File.expand_path('../example/ios/Runner.xcodeproj', __dir__)
EXTENSION_NAME = 'CounterWidget'
APP_GROUP = 'group.dev.openbot.flutterNativeWidgetsExample'
BUNDLE_ID = 'dev.openbot.flutterNativeWidgetsExample.CounterWidget'

project = Xcodeproj::Project.open(PROJECT_PATH)

runner = project.targets.find { |t| t.name == 'Runner' }
abort 'No se encontró el target Runner' unless runner

extension = project.targets.find { |t| t.name == EXTENSION_NAME }
if extension.nil?
  extension = project.new_target(:app_extension, EXTENSION_NAME, :ios, '17.0')

  group = project.main_group.find_subpath(EXTENSION_NAME, true)
  group.set_source_tree('<group>')
  group.set_path(EXTENSION_NAME)
  group.new_reference('Info.plist')
  group.new_reference("#{EXTENSION_NAME}.entitlements")
  swift_ref = group.new_reference("#{EXTENSION_NAME}.swift")
  extension.add_file_references([swift_ref])
end

extension.build_configurations.each do |config|
  config.build_settings.merge!(
    'INFOPLIST_FILE' => "#{EXTENSION_NAME}/Info.plist",
    'PRODUCT_BUNDLE_IDENTIFIER' => BUNDLE_ID,
    'PRODUCT_NAME' => '$(TARGET_NAME)',
    'SWIFT_VERSION' => '5.0',
    'IPHONEOS_DEPLOYMENT_TARGET' => '17.0',
    'TARGETED_DEVICE_FAMILY' => '1,2',
    'CODE_SIGN_ENTITLEMENTS' => "#{EXTENSION_NAME}/#{EXTENSION_NAME}.entitlements",
    'CODE_SIGN_STYLE' => 'Automatic',
    'SKIP_INSTALL' => 'YES',
    'CURRENT_PROJECT_VERSION' => '1',
    'MARKETING_VERSION' => '1.0',
    'GENERATE_INFOPLIST_FILE' => 'NO'
  )
end

runner.build_configurations.each do |config|
  config.build_settings['CODE_SIGN_ENTITLEMENTS'] = 'Runner/Runner.entitlements'
end

embed = runner.copy_files_build_phases.find { |p| p.name == 'Embed App Extensions' }
embed ||= runner.new_copy_files_build_phase('Embed App Extensions')
embed.symbol_dst_subfolder_spec = :plug_ins
unless embed.files_references.include?(extension.product_reference)
  embed.add_file_reference(extension.product_reference)
end

# La fase de embed debe ir antes de "Thin Binary" de Flutter, que escribe en
# el bundle de la app; si queda después, Xcode detecta un ciclo de build.
thin_binary_index = runner.build_phases.index do |phase|
  phase.is_a?(Xcodeproj::Project::Object::PBXShellScriptBuildPhase) &&
    phase.name == 'Thin Binary'
end
runner.build_phases.delete(embed)
runner.build_phases.insert(thin_binary_index || runner.build_phases.length, embed)

already_depends = runner.dependencies.any? { |d| d.target&.name == EXTENSION_NAME }
runner.add_dependency(extension) unless already_depends

project.save
puts "Extensión #{EXTENSION_NAME} añadida con App Group #{APP_GROUP}."
