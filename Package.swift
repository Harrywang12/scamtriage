// swift-tools-version: 6.1

import PackageDescription

let package = Package(
    name: "ScamTriageChromeHost",
    platforms: [.macOS(.v14)],
    products: [
        .executable(
            name: "scam-triage-chrome-host",
            targets: ["ScamTriageChromeHost"]
        ),
    ],
    targets: [
        .target(
            name: "BrowserBridgeProtocol",
            path: "macos/ScamTriage/Shared"
        ),
        .target(
            name: "ChromeNativeMessagingHostCore",
            dependencies: ["BrowserBridgeProtocol"],
            path: "chrome-host/Sources/ChromeNativeMessagingHostCore"
        ),
        .executableTarget(
            name: "ScamTriageChromeHost",
            dependencies: ["ChromeNativeMessagingHostCore"],
            path: "chrome-host/Sources/ScamTriageChromeHost"
        ),
        .testTarget(
            name: "ChromeNativeMessagingHostTests",
            dependencies: [
                "BrowserBridgeProtocol",
                "ChromeNativeMessagingHostCore",
            ],
            path: "chrome-host/Tests/ChromeNativeMessagingHostTests"
        ),
    ]
)
