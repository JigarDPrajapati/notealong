// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "NoteAlong",
    platforms: [
        .macOS(.v13)
    ],
    targets: [
        .executableTarget(
            name: "NoteAlong",
            path: "Sources/NoteAlong"
        )
    ]
)
