// swift-tools-version: 5.9
import PackageDescription

let sdk = ".sdk/5.3.110/linphone-sdk/apple-darwin"
let frameworks = [
    "ZXing",
    "bctoolbox-ios",
    "bctoolbox-tester",
    "bctoolbox",
    "belcard",
    "belle-sip",
    "belr",
    "lime",
    "limetester",
    "linphone",
    "linphonetester",
    "mediastreamer2",
    "msamr",
    "mscodec2",
    "msopenh264",
    "mssilk",
    "mswebrtc",
    "ortp",
]

let package = Package(
    name: "LinphoneSDK",
    platforms: [.iOS(.v17)],
    products: [.library(name: "linphonesw", type: .static, targets: ["linphonesw"])],
    targets: [
        .target(
            name: "linphonesw",
            dependencies: frameworks.map { .target(name: $0) },
            path: "\(sdk)/share/linphonesw"
        ),
    ] + frameworks.map { name in
        .binaryTarget(name: name, path: "\(sdk)/XCFrameworks/\(name).xcframework")
    }
)
