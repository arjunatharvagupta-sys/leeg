// swift-tools-version: 5.10
//
// LeagueCore — the platform-neutral core of the Leeg app.
// Models, sport definitions, tennis + bracket logic, and date formatting,
// all pure Swift (Foundation only) so it unit-tests with `swift test`
// on any machine and is shared by the iOS app.
import PackageDescription

let package = Package(
    name: "LeagueCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v13),
    ],
    products: [
        .library(name: "LeagueCore", targets: ["LeagueCore"]),
    ],
    targets: [
        .target(name: "LeagueCore"),
        .testTarget(name: "LeagueCoreTests", dependencies: ["LeagueCore"]),
    ]
)
