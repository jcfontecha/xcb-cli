import Foundation

enum XCBError: Error, CustomStringConvertible {
    case message(String)

    var description: String {
        switch self {
        case let .message(message):
            return message
        }
    }
}

struct XCBConfig: Codable {
    var version: Int
    var builds: [Build]
    var open: Open?

    struct Build: Codable {
        var id: String?
        var scheme: String
        var workspace: String?
        var project: String?
        var packageDir: String?
        var destination: String?
        var configuration: String?
        var sdk: String?
    }

    struct Open: Codable {
        var defaultTarget: String?
        var aliases: [String: String]?
    }
}

enum Container: Hashable {
    case workspace(URL)
    case project(URL)

    var path: URL {
        switch self {
        case let .workspace(url), let .project(url):
            return url
        }
    }

    var kind: String {
        switch self {
        case .workspace: return "workspace"
        case .project: return "project"
        }
    }
}

struct ResolvedBuild {
    var scheme: String
    var container: Container
    var destination: String?
    var configuration: String?
    var sdk: String?
}

@main
struct XCB {
    static func main() {
        do {
            try run()
        } catch {
            let message = (error as? XCBError)?.description ?? String(describing: error)
            FileHandle.standardError.write(Data((message + "\n").utf8))
            Foundation.exit(1)
        }
    }

    static func run() throws {
        var args = Array(CommandLine.arguments.dropFirst())
        if args.isEmpty || args[0] == "help" || args[0] == "--help" || args[0] == "-h" {
            print(usage())
            return
        }

        let (configPath, strippedArgs) = stripOption(args, name: "--config")
        args = strippedArgs

        switch args.first {
        case "schemes":
            try commandSchemes(args: Array(args.dropFirst()), configPath: configPath)
        case "init":
            try commandInit(args: Array(args.dropFirst()), configPath: configPath)
        case "open":
            try commandOpen(args: Array(args.dropFirst()), configPath: configPath)
        case "build":
            try commandBuild(args: Array(args.dropFirst()), configPath: configPath)
        default:
            try commandBuild(args: args, configPath: configPath)
        }
    }
}

// MARK: - Commands

func commandInit(args: [String], configPath: String?) throws {
    let configURL = try resolveConfigURL(configPath: configPath)
    let force = args.contains("--force")

    if FileManager.default.fileExists(atPath: configURL.path), !force {
        print("`xcb.json` already exists at \(configURL.path). Re-run with `xcb init --force` to overwrite.")
        try installCodexSkill(baseDir: configURL.deletingLastPathComponent())
        return
    }

    let template = XCBConfig(
        version: 1,
        builds: [
            .init(
                id: "app",
                scheme: "YourScheme",
                workspace: "YourApp.xcworkspace",
                project: nil,
                packageDir: nil,
                destination: "platform=iOS Simulator,name=iPhone 15",
                configuration: "Debug",
                sdk: nil
            ),
            .init(
                id: "package",
                scheme: "YourPackageScheme",
                workspace: nil,
                project: nil,
                packageDir: ".",
                destination: "generic/platform=iOS",
                configuration: "Debug",
                sdk: nil
            ),
        ],
        open: XCBConfig.Open(
            defaultTarget: "app",
            aliases: [
                "demo": "app",
                "pkg": "package",
            ]
        )
    )

    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
    let data = try encoder.encode(template)
    try data.write(to: configURL, options: .atomic)

    print("Wrote \(configURL.path)")

    // Install Codex skill for xcb configuration
    try installCodexSkill(baseDir: configURL.deletingLastPathComponent())
}

func installCodexSkill(baseDir: URL) throws {
    let skillDir = baseDir.appendingPathComponent(".codex/skills/xcb-config")
    try FileManager.default.createDirectory(at: skillDir, withIntermediateDirectories: true)

    let skillContent = """
---
name: xcb-config
description: Configure xcb.json to map Xcode schemes to workspaces/projects for building with xcb
---

# xcb Configuration Guide

xcb is a CLI wrapper around xcodebuild. The `xcb.json` file maps scheme names to their containers (workspace, project, or Swift package).

## Config Structure

```json
{
  "version": 1,
  "open": {
    "defaultTarget": "app",
    "aliases": {
      "demo": "demo-app",
      "kit": "packages"
    }
  },
  "builds": [
    {
      "id": "optional-identifier",
      "scheme": "SchemeName",
      "workspace": "Path/To/App.xcworkspace",
      "destination": "platform=iOS Simulator,name=iPhone 15",
      "configuration": "Debug"
    }
  ]
}
```

## Build Entry Fields

| Field | Required | Description |
|-------|----------|-------------|
| `scheme` | Yes | Xcode scheme name (must match exactly) |
| `workspace` | One of these | Path to `.xcworkspace` file |
| `project` | required | Path to `.xcodeproj` file |
| `packageDir` | | Path to Swift package directory |
| `id` | No | Identifier for the build entry |
| `destination` | No | xcodebuild destination string |
| `configuration` | No | Build configuration (Debug/Release) |
| `sdk` | No | SDK name (iphonesimulator, iphoneos, macosx) |

## Open Shortcuts

If your repo has multiple Xcode containers, configure which one `xcb open` should use:

```json
{
  "open": {
    "defaultTarget": "app",
    "aliases": {
      "demo": "demo-app",
      "kit": "packages"
    }
  }
}
```

- `open.defaultTarget` points to a build entry by `id` (preferred) or by `scheme`.
- `open.aliases` maps short names to build entry `id` (or scheme).

Then:

```bash
xcb open           # opens defaultTarget
xcb open demo      # opens aliases.demo
```

## Common Destinations

- iOS Simulator: `"platform=iOS Simulator,name=iPhone 15"`
- Generic iOS: `"generic/platform=iOS"`
- macOS: `"platform=macOS"`
- watchOS Simulator: `"platform=watchOS Simulator,name=Apple Watch Series 9 (45mm)"`

## How to Configure

1. Run `xcb schemes` to list available schemes from the workspace/project
2. For each scheme you want to build, add a build entry with:
   - The exact `scheme` name
   - The `workspace` or `project` path containing that scheme
   - Optional `destination` and `configuration`

## Example: App with SPM Dependencies

```json
{
  "version": 1,
  "builds": [
    {
      "id": "app",
      "scheme": "MyApp",
      "workspace": "MyApp.xcworkspace",
      "destination": "platform=iOS Simulator,name=iPhone 15",
      "configuration": "Debug"
    },
    {
      "id": "tests",
      "scheme": "MyAppTests",
      "workspace": "MyApp.xcworkspace",
      "destination": "platform=iOS Simulator,name=iPhone 15",
      "configuration": "Debug"
    }
  ]
}
```

## Example: Swift Package

```json
{
  "version": 1,
  "builds": [
    {
      "scheme": "MyLibrary",
      "packageDir": ".",
      "destination": "generic/platform=iOS"
    }
  ]
}
```

## Example: Swift Package that Uses UIKit (macOS `swift build` will fail)

If any package targets import UIKit, do **not** rely on `swift build` on macOS. Use an iOS Simulator destination in `xcb.json`:

```json
{
  "version": 1,
  "builds": [
    {
      "id": "uikit-package",
      "scheme": "MyUIKitPackage",
      "packageDir": ".",
      "destination": "platform=iOS Simulator,name=iPhone 15",
      "configuration": "Debug"
    }
  ]
}
```

Notes:
- `xcb` will auto-generate a `.xcodeproj` for the package if needed.
- If you **explicitly** pass `--destination` or `--sdk`, those override defaults.

## Usage After Configuration

```bash
xcb MyApp          # Build the MyApp scheme
xcb MyAppTests     # Build the test scheme
xcb schemes        # List all available schemes
```
"""

    let skillURL = skillDir.appendingPathComponent("SKILL.md")
    try skillContent.data(using: .utf8)?.write(to: skillURL, options: [.atomic])

    print("Wrote \(skillURL.path)")
}

func commandSchemes(args: [String], configPath: String?) throws {
    let json = args.contains("--json")
    let (workspace, args1) = stripOption(args, name: "--workspace")
    let (project, args2) = stripOption(args1, name: "--project")
    let (packageDir, args3) = stripOption(args2, name: "--package-dir")
    _ = args3

    let containers: [Container]
    if let workspace {
        containers = [.workspace(try resolvePath(workspace, relativeTo: FileManager.default.currentDirectoryPath))]
    } else if let project {
        containers = [.project(try resolvePath(project, relativeTo: FileManager.default.currentDirectoryPath))]
    } else if let packageDir {
        containers = try [resolvePackageContainer(packageDir: packageDir)]
    } else if let config = try loadConfigIfPresent(configPath: configPath) {
        containers = try containersFromConfig(config)
    } else {
        containers = try [autoDetectContainer(cwd: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))]
    }

    var byContainer: [(container: Container, schemes: [String])] = []
    for container in containers {
        let schemes = try listSchemes(container: container)
        byContainer.append((container: container, schemes: schemes))
    }

    if json {
        struct Output: Encodable {
            struct ContainerOut: Encodable {
                var kind: String
                var path: String
                var schemes: [String]
            }

            var schemes: [String]
            var containers: [ContainerOut]
        }

        let all = Array(Set(byContainer.flatMap { $0.schemes })).sorted()
        let containersOut = byContainer.map { item in
            Output.ContainerOut(kind: item.container.kind, path: item.container.path.path, schemes: item.schemes.sorted())
        }
        let output = Output(schemes: all, containers: containersOut)

        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(output)
        FileHandle.standardOutput.write(data)
        FileHandle.standardOutput.write(Data("\n".utf8))
    } else {
        let all = Array(Set(byContainer.flatMap { $0.schemes })).sorted()
        for scheme in all {
            print(scheme)
        }
    }
}

func commandOpen(args: [String], configPath: String?) throws {
    let alias = args.first { !$0.hasPrefix("-") }
    let (workspace, args1) = stripOption(args, name: "--workspace")
    let (project, args2) = stripOption(args1, name: "--project")
    let (packageDir, args3) = stripOption(args2, name: "--package-dir")
    _ = args3

    let container: Container
    if let workspace {
        container = .workspace(try resolvePath(workspace, relativeTo: FileManager.default.currentDirectoryPath))
    } else if let project {
        container = .project(try resolvePath(project, relativeTo: FileManager.default.currentDirectoryPath))
    } else if let packageDir {
        container = try resolvePackageContainer(packageDir: packageDir)
    } else if let config = try loadConfigIfPresent(configPath: configPath) {
        let containers = try containersFromConfig(config)
        if containers.count == 1, let only = containers.first {
            container = only
        } else if let choice = try resolveOpenTarget(from: config.config, baseDir: config.configURL.deletingLastPathComponent(), alias: alias) {
            container = choice
        } else {
            throw XCBError.message("Multiple containers found in config. Pass --workspace, --project, --package-dir, or configure `open.defaultTarget` / `open.aliases` in xcb.json.")
        }
    } else {
        container = try autoDetectContainer(cwd: URL(fileURLWithPath: FileManager.default.currentDirectoryPath))
    }

    try openInXcode(path: container.path)
    print("Opened \(container.path.path)")
}

func commandBuild(args: [String], configPath: String?) throws {
    guard let scheme = args.first, !scheme.hasPrefix("-") else {
        throw XCBError.message("Missing scheme.\n\n\(usage())")
    }

    let rest = Array(args.dropFirst())
    let (workspace, args1) = stripOption(rest, name: "--workspace")
    let (project, args2) = stripOption(args1, name: "--project")
    let (packageDir, args3) = stripOption(args2, name: "--package-dir")
    let (destination, args4) = stripOption(args3, name: "--destination")
    let (configuration, args5) = stripOption(args4, name: "--configuration")
    let (sdk, args6) = stripOption(args5, name: "--sdk")
    let quiet = args6.contains("--quiet")
    let verbose = args6.contains("--verbose")

    let resolved = try resolveBuild(
        scheme: scheme,
        workspace: workspace,
        project: project,
        packageDir: packageDir,
        destination: destination,
        configuration: configuration,
        sdk: sdk,
        configPath: configPath
    )

    try xcodebuild(
        build: resolved,
        quiet: quiet,
        verbose: verbose
    )
}

// MARK: - Config / Resolution

func resolveConfigURL(configPath: String?) throws -> URL {
    if let configPath {
        return try resolvePath(configPath, relativeTo: FileManager.default.currentDirectoryPath)
    }
    return URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("xcb.json")
}

func loadConfigIfPresent(configPath: String?) throws -> (config: XCBConfig, configURL: URL)? {
    let url = try resolveConfigURL(configPath: configPath)
    guard FileManager.default.fileExists(atPath: url.path) else { return nil }

    let data = try Data(contentsOf: url)
    let decoder = JSONDecoder()
    let config = try decoder.decode(XCBConfig.self, from: data)
    guard config.version == 1 else {
        throw XCBError.message("Unsupported config version \(config.version) in \(url.path).")
    }
    return (config: config, configURL: url)
}

func containersFromConfig(_ loaded: (config: XCBConfig, configURL: URL)) throws -> [Container] {
    let baseDir = loaded.configURL.deletingLastPathComponent()

    var containers = Set<Container>()
    for build in loaded.config.builds {
        if let workspace = build.workspace {
            containers.insert(.workspace(try resolvePath(workspace, relativeTo: baseDir.path)))
        } else if let project = build.project {
            containers.insert(.project(try resolvePath(project, relativeTo: baseDir.path)))
        } else if let packageDir = build.packageDir {
            containers.insert(try resolvePackageContainer(packageDir: resolvePath(packageDir, relativeTo: baseDir.path).path))
        }
    }

    if containers.isEmpty {
        throw XCBError.message("No build containers found in \(loaded.configURL.path). Add `workspace`, `project`, or `packageDir` to at least one entry.")
    }

    return Array(containers).sorted { $0.path.path < $1.path.path }
}

func resolveOpenTarget(from config: XCBConfig, baseDir: URL, alias: String?) throws -> Container? {
    let target: String?
    if let alias {
        target = config.open?.aliases?[alias] ?? alias
    } else {
        target = config.open?.defaultTarget
    }

    guard let target else { return nil }

    if let match = config.builds.first(where: { $0.id == target || $0.scheme == target }) {
        if let workspace = match.workspace {
            return .workspace(try resolvePath(workspace, relativeTo: baseDir.path))
        }
        if let project = match.project {
            return .project(try resolvePath(project, relativeTo: baseDir.path))
        }
        if let packageDir = match.packageDir {
            return try resolvePackageContainer(packageDir: resolvePath(packageDir, relativeTo: baseDir.path).path)
        }
        throw XCBError.message("Open target \(target) in xcb.json is missing `workspace`, `project`, or `packageDir`.")
    }

    throw XCBError.message("Open target \(target) not found in xcb.json. Use a build entry id or scheme.")
}

func resolveBuild(
    scheme: String,
    workspace: String?,
    project: String?,
    packageDir: String?,
    destination: String?,
    configuration: String?,
    sdk: String?,
    configPath: String?
) throws -> ResolvedBuild {
    if let workspace {
        return ResolvedBuild(
            scheme: scheme,
            container: .workspace(try resolvePath(workspace, relativeTo: FileManager.default.currentDirectoryPath)),
            destination: destination,
            configuration: configuration,
            sdk: sdk
        )
    }
    if let project {
        return ResolvedBuild(
            scheme: scheme,
            container: .project(try resolvePath(project, relativeTo: FileManager.default.currentDirectoryPath)),
            destination: destination,
            configuration: configuration,
            sdk: sdk
        )
    }
    if let packageDir {
        let resolvedPackageDir = try resolvePath(packageDir, relativeTo: FileManager.default.currentDirectoryPath).path
        let (finalDestination, finalSDK) = adjustDestinationForPackage(
            packageDir: resolvedPackageDir,
            destination: destination,
            sdk: sdk,
            destinationExplicit: destination != nil,
            sdkExplicit: sdk != nil
        )
        return ResolvedBuild(
            scheme: scheme,
            container: try resolvePackageContainer(packageDir: resolvedPackageDir),
            destination: finalDestination,
            configuration: configuration,
            sdk: finalSDK
        )
    }

    if let loaded = try loadConfigIfPresent(configPath: configPath) {
        let baseDir = loaded.configURL.deletingLastPathComponent()
        let matches = loaded.config.builds.filter { $0.scheme == scheme }
        if matches.count > 1 {
            throw XCBError.message("Multiple entries match scheme \(scheme) in \(loaded.configURL.path). Make schemes unique or disambiguate by passing `--workspace`, `--project`, or `--package-dir`.")
        }
        if let match = matches.first {
            let container: Container
            if let workspace = match.workspace {
                container = .workspace(try resolvePath(workspace, relativeTo: baseDir.path))
            } else if let project = match.project {
                container = .project(try resolvePath(project, relativeTo: baseDir.path))
            } else if let packageDir = match.packageDir {
                container = try resolvePackageContainer(packageDir: resolvePath(packageDir, relativeTo: baseDir.path).path)
            } else {
                throw XCBError.message("Config entry for scheme \(scheme) is missing `workspace`, `project`, or `packageDir` in \(loaded.configURL.path).")
            }

            var resolvedDestination = destination ?? match.destination
            var resolvedSDK = sdk ?? match.sdk
            if let packageDir = match.packageDir {
                let resolvedPackageDir = try resolvePath(packageDir, relativeTo: baseDir.path).path
                let adjusted = adjustDestinationForPackage(
                    packageDir: resolvedPackageDir,
                    destination: resolvedDestination,
                    sdk: resolvedSDK,
                    destinationExplicit: destination != nil,
                    sdkExplicit: sdk != nil
                )
                resolvedDestination = adjusted.destination
                resolvedSDK = adjusted.sdk
            }

            return ResolvedBuild(
                scheme: scheme,
                container: container,
                destination: resolvedDestination,
                configuration: configuration ?? match.configuration,
                sdk: resolvedSDK
            )
        }

        // If the config points at exactly one build container, allow building any scheme from it.
        let containers = try containersFromConfig(loaded)
        if containers.count == 1, let only = containers.first {
            let defaults = loaded.config.builds.first
            return ResolvedBuild(
                scheme: scheme,
                container: only,
                destination: destination ?? defaults?.destination,
                configuration: configuration ?? defaults?.configuration,
                sdk: sdk ?? defaults?.sdk
            )
        }
    }

    return ResolvedBuild(
        scheme: scheme,
        container: try autoDetectContainer(cwd: URL(fileURLWithPath: FileManager.default.currentDirectoryPath)),
        destination: destination,
        configuration: configuration,
        sdk: sdk
    )
}

func adjustDestinationForPackage(
    packageDir: String,
    destination: String?,
    sdk: String?,
    destinationExplicit: Bool,
    sdkExplicit: Bool
) -> (destination: String?, sdk: String?) {
    guard !destinationExplicit, !sdkExplicit else {
        return (destination, sdk)
    }

    guard packageUsesUIKit(packageDir: packageDir) else {
        return (destination, sdk)
    }

    if let destination, destination.contains("platform=macOS") {
        return (destination: "generic/platform=iOS Simulator", sdk: nil)
    }
    if let sdk, sdk.lowercased().contains("macos") {
        return (destination: "generic/platform=iOS Simulator", sdk: nil)
    }
    if destination == nil, sdk == nil {
        return (destination: "generic/platform=iOS Simulator", sdk: nil)
    }

    return (destination, sdk)
}

func packageUsesUIKit(packageDir: String) -> Bool {
    let baseURL = URL(fileURLWithPath: packageDir)
    let skipDirs: Set<String> = [".build", ".swiftpm", ".git", ".xcb-cache"]
    let fm = FileManager.default
    let keys: [URLResourceKey] = [.isDirectoryKey, .isRegularFileKey]

    guard let enumerator = fm.enumerator(
        at: baseURL,
        includingPropertiesForKeys: keys,
        options: [.skipsHiddenFiles]
    ) else {
        return false
    }

    for case let url as URL in enumerator {
        if skipDirs.contains(url.lastPathComponent), (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true {
            enumerator.skipDescendants()
            continue
        }
        if url.pathExtension == "swift" {
            if let contents = try? String(contentsOf: url, encoding: .utf8),
               contents.contains("import UIKit") {
                return true
            }
        }
    }
    return false
}

func resolvePackageContainer(packageDir: String) throws -> Container {
    let dirURL = try resolvePath(packageDir, relativeTo: FileManager.default.currentDirectoryPath)
    let workspace = dirURL.appendingPathComponent(".swiftpm/xcode/package.xcworkspace")
    if FileManager.default.fileExists(atPath: workspace.path),
       isUsableWorkspace(workspace) {
        return .workspace(workspace)
    }

    if let project = try onlyOne(listTopLevel(dirURL, ext: "xcodeproj")) {
        return .project(project)
    }

    // Try to generate an Xcode project for the package if missing.
    if try generatePackageXcodeProject(at: dirURL) {
        if FileManager.default.fileExists(atPath: workspace.path) {
            return .workspace(workspace)
        }
        if let project = try onlyOne(listTopLevel(dirURL, ext: "xcodeproj")) {
            return .project(project)
        }
    }

    throw XCBError.message(
        """
        Could not find a generated Xcode workspace/project for the Swift package at \(dirURL.path).

        Expected one of:
        - \(workspace.path) (created after opening the package in Xcode)
        - a top-level *.xcodeproj (via `xcrun swift package generate-xcodeproj`)
        """
    )
}

func generatePackageXcodeProject(at dir: URL) throws -> Bool {
    let args = ["swift", "package", "generate-xcodeproj"]
    let (code, _, err) = try runCapturing(command: "xcrun", args: args, cwd: dir)
    if code == 0 {
        return true
    }
    let stderr = String(decoding: err, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
    if !stderr.isEmpty {
        throw XCBError.message(
            """
            Failed to generate an Xcode project for the Swift package at \(dir.path).
            `xcrun swift package generate-xcodeproj` stderr:
            \(stderr)
            """
        )
    }
    return false
}

func isUsableWorkspace(_ url: URL) -> Bool {
    let args = ["xcodebuild", "-list", "-json", "-workspace", url.path]
    do {
        let (code, _, _) = try runCapturing(command: "xcrun", args: args, cwd: nil)
        return code == 0
    } catch {
        return false
    }
}

func autoDetectContainer(cwd: URL) throws -> Container {
    let packageSwift = cwd.appendingPathComponent("Package.swift")
    if FileManager.default.fileExists(atPath: packageSwift.path) {
        return try resolvePackageContainer(packageDir: cwd.path)
    }

    let workspaces = try listTopLevel(cwd, ext: "xcworkspace")
    if let only = onlyOne(workspaces) {
        return .workspace(only)
    }

    let projects = try listTopLevel(cwd, ext: "xcodeproj")
    if let only = onlyOne(projects) {
        return .project(only)
    }

    func describe(_ urls: [URL]) -> String {
        if urls.isEmpty { return "(none)" }
        return urls.map { $0.lastPathComponent }.sorted().joined(separator: ", ")
    }

    throw XCBError.message(
        """
        Could not auto-detect a single Xcode workspace/project in \(cwd.path).

        Found workspaces: \(describe(workspaces))
        Found projects: \(describe(projects))

        Fix: create `xcb.json` (run `xcb init`) or pass `--workspace` / `--project` / `--package-dir`.
        """
    )
}

func listSchemes(container: Container) throws -> [String] {
    let args: [String]
    switch container {
    case let .workspace(url):
        args = ["xcodebuild", "-list", "-json", "-workspace", url.path]
    case let .project(url):
        args = ["xcodebuild", "-list", "-json", "-project", url.path]
    }

    let (code, out, err) = try runCapturing(command: "xcrun", args: args, cwd: nil)
    guard code == 0 else {
        let stderr = String(decoding: err, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        throw XCBError.message("`xcodebuild -list` failed for \(container.path.path):\n\(stderr)")
    }

    struct ListOutput: Decodable {
        struct Item: Decodable {
            var name: String?
            var schemes: [String]?
        }
        var project: Item?
        var workspace: Item?
    }

    let decoded = try JSONDecoder().decode(ListOutput.self, from: out)
    let schemes = decoded.workspace?.schemes ?? decoded.project?.schemes ?? []
    return schemes
}

// MARK: - Xcode Build

func xcodebuild(build: ResolvedBuild, quiet: Bool, verbose: Bool) throws {
    var args: [String] = ["xcodebuild"]

    switch build.container {
    case let .workspace(url):
        args += ["-workspace", url.path]
    case let .project(url):
        args += ["-project", url.path]
    }

    args += ["-scheme", build.scheme]

    if let configuration = build.configuration {
        args += ["-configuration", configuration]
    }
    if let sdk = build.sdk {
        args += ["-sdk", sdk]
    }
    if let destination = build.destination {
        args += ["-destination", destination]
    }
    if let packageCachePath = defaultPackageCachePath() {
        args += ["-packageCachePath", packageCachePath.path]
    }
    if quiet {
        args += ["-quiet"]
    }

    // No -derivedDataPath: intentionally reuses user's Xcode DerivedData.
    let code: Int32
    let env = xcodebuildEnvironment()
    if verbose {
        code = try runStreaming(command: "xcrun", args: args + ["build"], cwd: nil, env: env)
    } else {
        let prettyCode = try runXcodebuildPretty(args: args + ["build"], env: env)
        if prettyCode != 0 {
            // If xcpretty causes a failure (common in sandboxed/non-interactive envs), retry raw output.
            code = try runStreaming(command: "xcrun", args: args + ["build"], cwd: nil, env: env)
        } else {
            code = prettyCode
        }
    }
    guard code == 0 else {
        throw XCBError.message(
            """
            Build failed (exit code \(code)).

            Tip: if you see a destination error, pass `--destination 'generic/platform=iOS'` (or set it in `xcb.json`).
            """
        )
    }
}

@discardableResult
func runXcodebuildPretty(args: [String], env: [String: String]) throws -> Int32 {
    guard hasExecutableOnPath("xcpretty") else {
        // Fallback: raw output (still ok, but noisier).
        return try runStreaming(command: "xcrun", args: args, cwd: nil, env: env)
    }

    let buildProc = Process()
    buildProc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    buildProc.arguments = ["xcrun"] + args
    buildProc.environment = env

    let pipe = Pipe()
    buildProc.standardOutput = pipe
    buildProc.standardError = pipe

    let prettyProc = Process()
    prettyProc.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    prettyProc.arguments = ["xcpretty"]
    prettyProc.environment = env
    prettyProc.standardInput = pipe
    prettyProc.standardOutput = FileHandle.standardOutput
    prettyProc.standardError = FileHandle.standardError

    try prettyProc.run()
    try buildProc.run()
    buildProc.waitUntilExit()

    // Ensure xcpretty sees EOF.
    pipe.fileHandleForWriting.closeFile()
    prettyProc.waitUntilExit()

    return buildProc.terminationStatus
}

func hasExecutableOnPath(_ name: String) -> Bool {
    do {
        let (code, _, _) = try runCapturing(command: "which", args: [name], cwd: nil)
        return code == 0
    } catch {
        return false
    }
}

func xcodebuildEnvironment() -> [String: String] {
    var env = ProcessInfo.processInfo.environment
    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let cacheRoot = cwd.appendingPathComponent(".xcb-cache", isDirectory: true)

    var dirsToCreate: [URL] = []
    if env["SWIFTPM_CACHE_PATH"] == nil {
        let spmCache = cacheRoot.appendingPathComponent("swiftpm-cache", isDirectory: true)
        env["SWIFTPM_CACHE_PATH"] = spmCache.path
        dirsToCreate.append(spmCache)
    }
    if env["SWIFTPM_MANIFEST_CACHE_PATH"] == nil {
        let manifestCache = cacheRoot.appendingPathComponent("swiftpm-manifests", isDirectory: true)
        env["SWIFTPM_MANIFEST_CACHE_PATH"] = manifestCache.path
        dirsToCreate.append(manifestCache)
    }

    for dir in dirsToCreate {
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    }

    return env
}

func defaultPackageCachePath() -> URL? {
    let env = ProcessInfo.processInfo.environment
    if let override = env["XCB_PACKAGE_CACHE_PATH"], !override.isEmpty {
        return URL(fileURLWithPath: override)
    }

    let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
    let cacheRoot = cwd.appendingPathComponent(".xcb-cache", isDirectory: true)
    let packageCache = cacheRoot.appendingPathComponent("package-cache", isDirectory: true)
    try? FileManager.default.createDirectory(at: packageCache, withIntermediateDirectories: true)
    return packageCache
}

// MARK: - Process / IO

@discardableResult
func runStreaming(command: String, args: [String], cwd: URL?, env: [String: String]? = nil) throws -> Int32 {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = [command] + args
    if let cwd { process.currentDirectoryURL = cwd }
    process.environment = env
    process.standardInput = FileHandle.standardInput
    process.standardOutput = FileHandle.standardOutput
    process.standardError = FileHandle.standardError
    try process.run()
    process.waitUntilExit()
    return process.terminationStatus
}

func runCapturing(command: String, args: [String], cwd: URL?) throws -> (code: Int32, stdout: Data, stderr: Data) {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/env")
    process.arguments = [command] + args
    if let cwd { process.currentDirectoryURL = cwd }

    let outPipe = Pipe()
    let errPipe = Pipe()
    process.standardOutput = outPipe
    process.standardError = errPipe

    try process.run()
    process.waitUntilExit()

    let out = outPipe.fileHandleForReading.readDataToEndOfFile()
    let err = errPipe.fileHandleForReading.readDataToEndOfFile()
    return (process.terminationStatus, out, err)
}

func openInXcode(path: URL) throws {
    let process = Process()
    process.executableURL = URL(fileURLWithPath: "/usr/bin/open")
    process.arguments = ["-a", "Xcode", path.path]
    try process.run()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
        throw XCBError.message("Failed to open Xcode for \(path.path).")
    }
}

// MARK: - Arg Parsing Helpers

func stripOption(_ args: [String], name: String) -> (String?, [String]) {
    var out: [String] = []
    var value: String?
    var i = 0
    while i < args.count {
        let arg = args[i]
        if arg == name {
            guard i + 1 < args.count else { break }
            value = args[i + 1]
            i += 2
            continue
        }
        out.append(arg)
        i += 1
    }
    return (value, out)
}

// MARK: - Path Helpers

func resolvePath(_ path: String, relativeTo base: String) throws -> URL {
    let expanded: String
    if path.hasPrefix("~") {
        expanded = (path as NSString).expandingTildeInPath
    } else {
        expanded = path
    }

    let url = URL(fileURLWithPath: expanded, relativeTo: URL(fileURLWithPath: base))
    return url.standardizedFileURL
}

func listTopLevel(_ dir: URL, ext: String) throws -> [URL] {
    let items = try FileManager.default.contentsOfDirectory(
        at: dir,
        includingPropertiesForKeys: [.isRegularFileKey, .isDirectoryKey],
        options: [.skipsHiddenFiles]
    )
    return items.filter { $0.pathExtension == ext }
}

func onlyOne(_ urls: [URL]) -> URL? {
    urls.count == 1 ? urls[0] : nil
}

// MARK: - Usage

func usage() -> String {
    """
    Usage:
      xcb <scheme> [options]
      xcb build <scheme> [options]
      xcb schemes [--json] [--workspace <path> | --project <path> | --package-dir <dir>]
      xcb open [--workspace <path> | --project <path> | --package-dir <dir>]
      xcb init [--force]

    Options (build):
      --config <path>           Path to xcb.json (default: ./xcb.json)
      --workspace <path>        Build from this .xcworkspace
      --project <path>          Build from this .xcodeproj
      --package-dir <dir>       Treat <dir> as an SPM package (auto-generates .xcodeproj if needed)
      --destination <string>    xcodebuild destination (e.g. \"generic/platform=iOS\" or \"platform=iOS Simulator,name=iPhone 15\")
      --configuration <name>    e.g. Debug / Release
      --sdk <name>              e.g. iphonesimulator / iphoneos / macosx
      --quiet                   Pass -quiet to xcodebuild
      --verbose                 Disable xcpretty and show raw xcodebuild output

    Notes:
      - xcb does NOT set -derivedDataPath, so it reuses your normal Xcode DerivedData (warm builds).
      - To make `xcb <scheme>` reliable, add an entry in xcb.json mapping scheme -> workspace/project/packageDir.
      - `xcb init` always (re)installs the Codex skill under .codex/skills/xcb-config.
    """
}
