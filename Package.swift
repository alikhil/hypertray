// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "HyperTray", platforms: [.macOS(.v13)], products: [.executable(name: "HyperTray", targets: ["HyperTray"])], targets: [.executableTarget(name: "HyperTray", resources: [.process("Resources")]), .testTarget(name: "HyperTrayTests", dependencies: ["HyperTray"])])
