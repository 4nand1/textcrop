// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "TextCrop",
    platforms: [.macOS("13.0")],
    targets: [.executableTarget(name: "TextCrop")]
)
