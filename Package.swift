// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "north4000_slidepad_notes",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "north4000_slidepad_notes",
            path: "Sources/North4000SlidepadNotes"
        )
    ]
)
