// swift-tools-version: 6.0
import Foundation
import PackageDescription

// tinyasr is there only after scripts/tinyasr.sh. Without it the app builds and hears with macOS alone.
let tiny = URL(fileURLWithPath: #filePath).deletingLastPathComponent().appendingPathComponent("vendor/tinyasr").path
let hasTiny = FileManager.default.fileExists(atPath: tiny + "/libtinyasr.a")

let package = Package(
  name: "Unstuck",
  platforms: [.macOS(.v15)],
  targets: [
    .executableTarget(
      name: "Unstuck",
      dependencies: hasTiny ? ["CTinyASR"] : [],
      linkerSettings: hasTiny ? [.unsafeFlags(["\(tiny)/libtinyasr.a"])] : []),
    .testTarget(name: "UnstuckTests", dependencies: ["Unstuck"]),
  ] + (hasTiny ? [.systemLibrary(name: "CTinyASR", path: "vendor/tinyasr/include")] : [])
)
