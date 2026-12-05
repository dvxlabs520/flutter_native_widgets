// swift-tools-version: 5.9
// The swift-tools-version declares the minimum version of Swift required to build this package.

import PackageDescription

let package = Package(
    name: "flutter_native_widgets",
    platforms: [
        .iOS("15.0")
    ],
    products: [
        .library(name: "flutter-native-widgets", targets: ["flutter_native_widgets"])
    ],
    dependencies: [
        .package(name: "FlutterFramework", path: "../FlutterFramework")
    ],
    targets: [
        .target(
            name: "flutter_native_widgets",
            dependencies: [
                .product(name: "FlutterFramework", package: "FlutterFramework")
            ],
            resources: [
                // El plugin usa UserDefaults (API de motivo requerido) para
                // persistir el valor del widget en el App Group compartido
                // con la extensión WidgetKit; el manifiesto lo declara.
                .process("PrivacyInfo.xcprivacy"),

                // If you have other resources that need to be bundled with your plugin, refer to
                // the following instructions to add them:
                // https://developer.apple.com/documentation/xcode/bundling-resources-with-a-swift-package
            ]
        )
    ]
)
