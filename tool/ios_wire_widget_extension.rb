# Añade una extensión WidgetKit generada por fnw a un Runner.xcodeproj.
#
# Uso:
#   ruby tool/ios_wire_widget_extension.rb <ios-dir> <extension-name> <app-group> [bundle-id]
#
# - <ios-dir>:        carpeta ios/ del host (contiene Runner.xcodeproj y la
#                     carpeta <extension-name>/ copiada de generated/native).
# - <extension-name>: p. ej. CounterWidget (directorio con .swift, Info.plist
#                     y .entitlements generados).
# - <app-group>:      App Group compartido por app y extensión.
# - [bundle-id]:      bundle id de la extensión; por defecto
#                     "<bundle-id-de-Runner>.<extension-name>".
#
# Reproducible e idempotente: configura target, entitlements, Info.plist de
# la app (FlutterNativeWidgetsAppGroup/WidgetKind), fase Embed App Extensions
# antes de "Thin Binary" y App Group en los entitlements de la app.

require 'xcodeproj'
require 'plist'

ios_dir = ARGV[0] or abort 'uso: ios_wire_widget_extension.rb <ios-dir> <extension> <app-group> [bundle-id]'
extension_name = ARGV[1] or abort 'falta <extension-name>'
app_group = ARGV[2] or abort 'falta <app-group>'

project_path = File.join(ios_dir, 'Runner.xcodeproj')
abort "no existe #{project_path}" unless File.directory?(project_path)

project = Xcodeproj::Project.open(project_path)
runner = project.targets.find { |t| t.name == 'Runner' }
abort 'No se encontró el target Runner' unless runner

runner_bundle_id = runner.build_configurations.first.build_settings['PRODUCT_BUNDLE_IDENTIFIER']
bundle_id = ARGV[3] || "#{runner_bundle_id}.#{extension_name}"

extension = project.targets.find { |t| t.name == extension_name }
if extension.nil?
  extension = project.new_target(:app_extension, extension_name, :ios, '17.0')

  group = project.main_group.find_subpath(extension_name, true)
  group.set_source_tree('<group>')
  group.set_path(extension_name)
  group.new_reference('Info.plist')
  group.new_reference("#{extension_name}.entitlements")
  swift_ref = group.new_reference("#{extension_name}.swift")
  extension.add_file_references([swift_ref])
end

# Manifiesto de privacidad de la extensión (UserDefaults del App Group, API
# de motivo requerido): debe llegar como recurso al bundle .appex. Idempotente
# y también cuando el target ya existía de una integración anterior.
privacy_name = 'PrivacyInfo.xcprivacy'
if File.exist?(File.join(ios_dir, extension_name, privacy_name))
  group = project.main_group.find_subpath(extension_name, false) ||
          project.main_group.find_subpath(extension_name, true)
  privacy_ref = group.files.find { |f| f.display_name == privacy_name } ||
                group.new_reference(privacy_name)
  unless extension.resources_build_phase.files_references.include?(privacy_ref)
    extension.resources_build_phase.add_file_reference(privacy_ref)
  end
end

extension.build_configurations.each do |config|
  config.build_settings.merge!(
    'INFOPLIST_FILE' => "#{extension_name}/Info.plist",
    'PRODUCT_BUNDLE_IDENTIFIER' => bundle_id,
    'PRODUCT_NAME' => '$(TARGET_NAME)',
    'SWIFT_VERSION' => '5.0',
    'IPHONEOS_DEPLOYMENT_TARGET' => '17.0',
    'TARGETED_DEVICE_FAMILY' => '1,2',
    'CODE_SIGN_ENTITLEMENTS' => "#{extension_name}/#{extension_name}.entitlements",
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
  phase.is_a?(Xcodeproj::Project::Object::PBXShellScriptBuildPhase) && phase.name == 'Thin Binary'
end
embed_index = runner.build_phases.index(embed)
if thin_binary_index && embed_index > thin_binary_index
  runner.build_phases.delete_at(embed_index)
  runner.build_phases.insert(thin_binary_index, embed)
end

project.save

# Info.plist de la app: las dos claves que el plugin lee en runtime.
runner_plist = File.join(ios_dir, 'Runner', 'Info.plist')
plist = Plist.parse_xml(runner_plist)
plist['FlutterNativeWidgetsAppGroup'] = app_group
plist['FlutterNativeWidgetsWidgetKind'] = extension_name
File.write(runner_plist, plist.to_plist)

# Entitlements de la app con el App Group (la extensión ya trae los suyos
# generados por fnw).
runner_ent = File.join(ios_dir, 'Runner', 'Runner.entitlements')
ent = File.exist?(runner_ent) ? Plist.parse_xml(runner_ent) : {}
groups = ent['com.apple.security.application-groups'] || []
groups << app_group unless groups.include?(app_group)
ent['com.apple.security.application-groups'] = groups
File.write(runner_ent, ent.to_plist)

puts "extensión #{extension_name} integrada en #{project_path} (app group #{app_group})"
