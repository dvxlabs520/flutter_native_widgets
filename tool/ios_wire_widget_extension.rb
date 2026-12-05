# Adds a generated WidgetKit extension to Runner.xcodeproj.
#
# ruby tool/ios_wire_widget_extension.rb <ios-dir> <extension-name> <app-group>
# [bundle-id]
#
# Copy the generated extension directory (Swift, plist, and entitlements) beside
# Runner.xcodeproj under <ios-dir>. Pass the directory name as <extension-name> and
# the shared App Group as <app-group>. The extension bundle ID defaults to the Runner
# bundle ID followed by the extension name. Running the script again preserves the
# target and configures entitlements, app plist keys, and embedding before Thin
# Binary.

require 'xcodeproj'
require 'plist'

ios_dir = ARGV[0] or abort 'usage: ios_wire_widget_extension.rb <ios-dir> <extension> <app-group> [bundle-id]'
extension_name = ARGV[1] or abort 'missing <extension-name>'
app_group = ARGV[2] or abort 'missing <app-group>'

project_path = File.join(ios_dir, 'Runner.xcodeproj')
abort "project not found: #{project_path}" unless File.directory?(project_path)

project = Xcodeproj::Project.open(project_path)
runner = project.targets.find { |t| t.name == 'Runner' }
abort 'Runner target not found' unless runner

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

# Add the privacy manifest declaring App Group UserDefaults to the extension
# resources, including targets from earlier runs.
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

# Embed the extension before Flutter’s Thin Binary phase writes to the app bundle to
# avoid a build cycle.
thin_binary_index = runner.build_phases.index do |phase|
  phase.is_a?(Xcodeproj::Project::Object::PBXShellScriptBuildPhase) && phase.name == 'Thin Binary'
end
embed_index = runner.build_phases.index(embed)
if thin_binary_index && embed_index > thin_binary_index
  runner.build_phases.delete_at(embed_index)
  runner.build_phases.insert(thin_binary_index, embed)
end

project.save

# Write the two keys the plugin reads from the app’s Info.plist.
runner_plist = File.join(ios_dir, 'Runner', 'Info.plist')
plist = Plist.parse_xml(runner_plist)
plist['FlutterNativeWidgetsAppGroup'] = app_group
plist['FlutterNativeWidgetsWidgetKind'] = extension_name
File.write(runner_plist, plist.to_plist)

# Add the App Group to the app entitlements. The extension includes generated
# entitlements.
runner_ent = File.join(ios_dir, 'Runner', 'Runner.entitlements')
ent = File.exist?(runner_ent) ? Plist.parse_xml(runner_ent) : {}
groups = ent['com.apple.security.application-groups'] || []
groups << app_group unless groups.include?(app_group)
ent['com.apple.security.application-groups'] = groups
File.write(runner_ent, ent.to_plist)

puts "Added #{extension_name} to #{project_path} (App Group #{app_group})"
