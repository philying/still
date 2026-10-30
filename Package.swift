// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StillAuthenticator",
    platforms: [.iOS(.v17), .macOS(.v14)],
    products: [
        .library(name: "AuthenticatorCore", targets: ["AuthenticatorCore"]),
        .library(name: "AuthenticatorApplication", targets: ["AuthenticatorApplication"])
    ],
    targets: [
        .target(name: "AuthenticatorCore"),
        .target(name: "AuthenticatorApplication", dependencies: ["AuthenticatorCore"]),
        .testTarget(name: "AuthenticatorCoreTests", dependencies: ["AuthenticatorCore"]),
        .testTarget(name: "AuthenticatorApplicationTests", dependencies: ["AuthenticatorApplication"])
    ]
)
