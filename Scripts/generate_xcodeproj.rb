#!/usr/bin/env ruby
# Builds NexusWallet.xcodeproj from scratch. The project is checked in, so you
# only need this to recreate it, for example after a bad merge:
#
#   gem install xcodeproj && ruby Scripts/generate_xcodeproj.rb --force
#
# It replaces the project file, so targets or files added in Xcode must also be
# added here. Build settings live in Config/*.xcconfig, not in the project.
require "xcodeproj"

ROOT = File.expand_path("..", __dir__)
PROJECT_PATH = File.join(ROOT, "NexusWallet.xcodeproj")
PACKAGE_PATH = "Packages/NexusKit"
PACKAGE_TESTS = Dir.children(File.join(ROOT, PACKAGE_PATH, "Tests")).sort
OFFLINE_ARGUMENT = "-NexusOffline" # AppLaunch.offlineArgument

if File.exist?(PROJECT_PATH) && !ARGV.include?("--force")
  abort "NexusWallet.xcodeproj already exists. Pass --force to replace it."
end

project = Xcodeproj::Project.new(PROJECT_PATH, false, 60) # Xcode 15 file format
project.root_object.preferred_project_object_version = "60"
project.root_object.attributes["LastUpgradeCheck"] = "1600"
project.root_object.attributes["LastSwiftUpdateCheck"] = "1600"

package = project.new(Xcodeproj::Project::Object::XCLocalSwiftPackageReference)
package.relative_path = PACKAGE_PATH
project.root_object.package_references << package
# Also show the package in the navigator, so its files can be edited there.
project.main_group.new_file(PACKAGE_PATH).last_known_file_type = "wrapper"

# Mirror these folders in the project navigator.
configs = {}
config_group = project.main_group.new_group("Config", "Config")
Dir.children(File.join(ROOT, "Config")).sort.each do |name|
  next if name == "Local.xcconfig"
  configs[name] = config_group.new_file(name)
end
docs_group = project.main_group.new_group("docs", "docs")
Dir.children(File.join(ROOT, "docs")).sort.each { |name| docs_group.new_file(name) }
project.main_group.new_file("README.md")
apps_group = project.main_group.new_group("Apps", "Apps")
tests_group = project.main_group.new_group("Tests", "Tests")
test_files = %w[AppTests UITests].to_h do |folder|
  group = tests_group.new_group(folder, folder)
  names = Dir.children(File.join(ROOT, "Tests", folder)).grep(/\.swift\z/).sort
  [folder, names.map { |name| group.new_file(name) }]
end

project.build_configurations.each do |configuration|
  configuration.base_configuration_reference = configs.fetch("Project.xcconfig")
  # Library defaults that would override our .xcconfig files.
  %w[SWIFT_VERSION PRODUCT_NAME].each { |name| configuration.build_settings.delete(name) }
end

def configure(target, xcconfig, settings = {})
  target.build_configurations.each do |configuration|
    configuration.base_configuration_reference = xcconfig
    configuration.build_settings.replace(settings)
  end
  # The Ruby library links Foundation/Cocoa by default; Swift links them itself.
  target.frameworks_build_phase.clear
end

def link(project, target, package, *products)
  products.each do |name|
    product = project.new(Xcodeproj::Project::Object::XCSwiftPackageProductDependency)
    product.product_name = name
    product.package = package
    target.package_product_dependencies << product
    build_file = project.new(Xcodeproj::Project::Object::PBXBuildFile)
    build_file.product_ref = product
    target.frameworks_build_phase.files << build_file
  end
end

def testable(name, blueprint, buildable, container)
  <<~XML
    <TestableReference skipped = "NO">
      <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "#{blueprint}" BuildableName = "#{buildable}" BlueprintName = "#{name}" ReferencedContainer = "container:#{container}"/>
    </TestableReference>
  XML
end

def scheme_xml(app, tests)
  app_reference = <<~XML.chomp
    <BuildableReference BuildableIdentifier = "primary" BlueprintIdentifier = "#{app.uuid}" BuildableName = "NexusWallet.app" BlueprintName = "#{app.name}" ReferencedContainer = "container:NexusWallet.xcodeproj"/>
  XML
  testables = PACKAGE_TESTS.map { |name| testable(name, name, name, PACKAGE_PATH) } +
              tests.map { |t| testable(t.name, t.uuid, "#{t.name}.xctest", "NexusWallet.xcodeproj") }
  <<~XML
    <?xml version="1.0" encoding="UTF-8"?>
    <Scheme LastUpgradeVersion = "1600" version = "1.7">
    <BuildAction parallelizeBuildables = "YES" buildImplicitDependencies = "YES">
    <BuildActionEntries>
    <BuildActionEntry buildForTesting = "YES" buildForRunning = "YES" buildForProfiling = "YES" buildForArchiving = "YES" buildForAnalyzing = "YES">
    #{app_reference}
    </BuildActionEntry>
    </BuildActionEntries>
    </BuildAction>
    <TestAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" shouldUseLaunchSchemeArgsEnv = "NO">
    <MacroExpansion>
    #{app_reference}
    </MacroExpansion>
    <CommandLineArguments>
    <CommandLineArgument argument = "#{OFFLINE_ARGUMENT}" isEnabled = "YES"/>
    </CommandLineArguments>
    <Testables>
    #{testables.join.chomp}
    </Testables>
    </TestAction>
    <LaunchAction buildConfiguration = "Debug" selectedDebuggerIdentifier = "Xcode.DebuggerFoundation.Debugger.LLDB" selectedLauncherIdentifier = "Xcode.DebuggerFoundation.Launcher.LLDB" launchStyle = "0" useCustomWorkingDirectory = "NO" ignoresPersistentStateOnLaunch = "NO" debugDocumentVersioning = "YES" debugServiceExtension = "internal" allowLocationSimulation = "YES">
    <BuildableProductRunnable runnableDebuggingMode = "0">
    #{app_reference}
    </BuildableProductRunnable>
    <CommandLineArguments>
    <CommandLineArgument argument = "#{OFFLINE_ARGUMENT}" isEnabled = "NO"/>
    </CommandLineArguments>
    </LaunchAction>
    <ProfileAction buildConfiguration = "Release" shouldUseLaunchSchemeArgsEnv = "YES" savedToolIdentifier = "" useCustomWorkingDirectory = "NO" debugDocumentVersioning = "YES">
    <BuildableProductRunnable runnableDebuggingMode = "0">
    #{app_reference}
    </BuildableProductRunnable>
    </ProfileAction>
    <AnalyzeAction buildConfiguration = "Debug"/>
    <ArchiveAction buildConfiguration = "Release" revealArchiveInOrganizer = "YES"/>
    </Scheme>
  XML
end

schemes = {}
{
  "iOS" => { platform: :ios, version: "17.0", host: "NexusWallet.app/NexusWallet" },
  "macOS" => { platform: :osx, version: "14.0", host: "NexusWallet.app/Contents/MacOS/NexusWallet" },
}.each do |name, info|
  app = project.new_target(:application, "NexusWallet-#{name}", info[:platform], info[:version], nil, :swift)
  app.product_reference.path = "NexusWallet.app"
  configure(app, configs.fetch("#{name}-App.xcconfig"))
  link(project, app, package, "NexusAppUI")
  group = apps_group.new_group(name, name)
  Dir.children(File.join(ROOT, "Apps", name)).sort.each do |file|
    reference = group.new_file(file)
    file.end_with?(".swift") ? app.add_file_references([reference]) : app.add_resources([reference])
  end

  unit = project.new_target(:unit_test_bundle, "NexusWallet-#{name}-Tests", info[:platform], info[:version], nil, :swift)
  configure(unit, configs.fetch("#{name}-Tests.xcconfig"),
            "TEST_HOST" => "$(BUILT_PRODUCTS_DIR)/#{info[:host]}", "BUNDLE_LOADER" => "$(TEST_HOST)")
  link(project, unit, package, "NexusSecurity")
  unit.add_file_references(test_files.fetch("AppTests"))
  unit.add_dependency(app)

  ui = project.new_target(:ui_test_bundle, "NexusWallet-#{name}-UITests", info[:platform], info[:version], nil, :swift)
  configure(ui, configs.fetch("#{name}-Tests.xcconfig"), "TEST_TARGET_NAME" => app.name)
  ui.add_file_references(test_files.fetch("UITests"))
  ui.add_dependency(app)

  project.root_object.attributes["TargetAttributes"] ||= {}
  [unit, ui].each { |t| project.root_object.attributes["TargetAttributes"][t.uuid] = { "TestTargetID" => app.uuid } }
  schemes[name] = [app, [unit, ui]]
end

project.frameworks_group.clear # Unused references to Foundation and Cocoa.
project.save
workspace_folder = File.join(PROJECT_PATH, "project.xcworkspace")
FileUtils.mkdir_p(workspace_folder)
File.write(File.join(workspace_folder, "contents.xcworkspacedata"), <<~XML)
  <?xml version="1.0" encoding="UTF-8"?>
  <Workspace version = "1.0">
     <FileRef location = "self:"/>
  </Workspace>
XML
scheme_folder = File.join(PROJECT_PATH, "xcshareddata", "xcschemes")
FileUtils.mkdir_p(scheme_folder)
schemes.each do |name, (app, tests)|
  File.write(File.join(scheme_folder, "NexusWallet #{name}.xcscheme"), scheme_xml(app, tests))
end
puts "Created #{PROJECT_PATH}"
