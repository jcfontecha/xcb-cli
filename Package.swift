// swift-tools-version: 6.2
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "xcb",
    products: [
        .executable(name: "xcb", targets: ["xcb"]),
    ],
    targets: [
        .executableTarget(name: "xcb"),
    ],
)
