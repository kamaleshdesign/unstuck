// swift-tools-version: 6.0
import PackageDescription

let package = Package(
  name: "Unstuck",
  platforms: [.macOS(.v15)],
  targets: [
    .executableTarget(name: "Unstuck"),
    .testTarget(name: "UnstuckTests", dependencies: ["Unstuck"]),
  ]
)
