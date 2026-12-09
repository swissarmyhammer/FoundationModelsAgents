// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

// The integration suites are in this nested package, as in the peer packages
// (FoundationModelsRouter, FoundationModelsMultitool). The package boundary is
// the split between the unit tests and the integration tests:
//
// - `swift test` at the repository root runs only the unit tests. The root
//   manifest names no target of this package, thus the root build cannot see
//   it. No `--skip`, no name filter, and no environment variable is necessary.
// - `cd IntegrationTests && swift test` (or
//   `swift test --package-path IntegrationTests`) runs the integration
//   suites. Each suite uses real `mlx-community` models, and some suites use
//   the network.
//
// No source of this package reads an environment variable to select or skip
// a test, and no source may start to do so. `IntegrationPackageTests` in the
// root package pins this.
//
// SwiftPM manifests cannot import each other, thus the dependency pins below
// repeat the pins of `../Package.swift`. Each URL and each requirement must be
// the same as in the root manifest, because this package depends on the root
// package by path, and two different pins do not resolve.

/// The name of the package under test. It is also the name of the folder
/// `..`, which is the identity of the path dependency.
let rootPackageName = "FoundationModelsAgents"

/// The name of the integration test target.
let integrationTargetName = "AgentsIntegrationTests"

/// The GitHub organization URL for the swissarmyhammer sibling packages. It
/// is the same as `swissArmyHammerOrg` of the root manifest.
let swissArmyHammerOrg = "git@github.com:swissarmyhammer/"

/// The name of the FoundationModelsRouter package.
let routerPackageName = "FoundationModelsRouter"

/// The name of the FoundationModelsExtras package.
let extrasPackageName = "FoundationModelsExtras"

/// The name of the FoundationModelsMarketplaces package.
let marketplacesPackageName = "FoundationModelsMarketplaces"

/// The name of the FoundationModelsSkills package.
let skillsPackageName = "FoundationModelsSkills"

/// The products that the integration test target links.
let integrationDependencies: [Target.Dependency] = [
    // The library under test.
    .product(name: rootPackageName, package: rootPackageName),
    // `Router`, `ProfileDefinition`, `LanguageModelProfile`, and
    // `LiveModelLoader`. `LiveModelLoader()` loads each model through the
    // Extras `MLXModelLoader`, thus this package links no model package of
    // its own.
    .product(name: routerPackageName, package: routerPackageName),
    // `MetalLibraryTestBootstrap`, which the live profile reads before the
    // first resolve.
    .product(name: "\(routerPackageName)TestSupport", package: routerPackageName),
    // `DotfolderStack` for the local layer.
    .product(name: extrasPackageName, package: extrasPackageName),
    // `MarketplaceSource` and `MarketplaceStore`.
    .product(name: "Marketplace", package: marketplacesPackageName),
    // `GitFixtureRepository` and `MarketplaceStoreFixture`.
    .product(name: "MarketplaceFixtures", package: marketplacesPackageName),
    // `SkillsRegistry` for the environment of each run.
    .product(name: skillsPackageName, package: skillsPackageName),
    // `FolderWatcher`: the one watcher of the test process
    // (`LiveFolderWatch`), which the router of the live profile takes.
    .product(name: "FolderWatch", package: "FolderWatch")
]

/// The integration suites of `FoundationModelsAgents`.
let package = Package(
    name: "IntegrationTests",
    // macOS 27 only, the same floor as `../Package.swift`.
    platforms: [
        .macOS("27.0")
    ],
    dependencies: [
        .package(path: ".."),
        .package(url: "\(swissArmyHammerOrg)\(routerPackageName).git", branch: "main"),
        .package(url: "\(swissArmyHammerOrg)\(extrasPackageName).git", branch: "main"),
        .package(url: "\(swissArmyHammerOrg)\(marketplacesPackageName).git", branch: "main"),
        .package(url: "\(swissArmyHammerOrg)\(skillsPackageName).git", branch: "main"),
        // The same URL as the FolderWatch pin of `FoundationModelsSkills`.
        .package(url: "\(swissArmyHammerOrg)FolderWatch.git", branch: "main")
    ],
    targets: [
        // The live suites. Each suite resolves the real profile of
        // `LiveProfile` or reads a real marketplace on the network. This
        // target is only in this package, thus a root `swift test` cannot
        // see it.
        .testTarget(
            name: integrationTargetName,
            dependencies: integrationDependencies,
            path: "Tests/\(integrationTargetName)"
        )
    ]
)

// FoundationModelsRouter links llama.cpp through C++ interop, and a Swift
// module that imports a C++-interop module must build in the same mode. Thus
// each target that reaches Router, directly or through a sibling, needs it.
for target in package.targets where target.type != .plugin {
    target.swiftSettings = (target.swiftSettings ?? []) + [.interoperabilityMode(.Cxx)]
}
