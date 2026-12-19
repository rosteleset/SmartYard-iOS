// swift-tools-version: 5.9
import Foundation
import PackageDescription

let local = URL(fileURLWithPath: #filePath).deletingLastPathComponent()
    .appendingPathComponent("PrivateProvider").resolvingSymlinksInPath()
let enabled = FileManager.default.fileExists(atPath: local.appendingPathComponent("Package.swift").path)

let package = Package(
    name: "BluetoothAccess",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "BluetoothAccess", targets: ["BluetoothAccess"])],
    dependencies: enabled ? [.package(name: "SmartYardBLE-iOS", path: local.path)] : [],
    targets: [
        .target(
            name: "BluetoothAccess",
            dependencies: enabled ? [.product(name: "SmartYardBLE", package: "SmartYardBLE-iOS")] : [],
            swiftSettings: enabled ? [.define("WITH_BLE_PROVIDER")] : []
        ),
        .testTarget(name: "BluetoothAccessTests", dependencies: ["BluetoothAccess"])
    ]
)
