// swift-tools-version: 6.0
import PackageDescription

// scripts/build-whisper.sh puts whisper.cpp's header and static libraries here.
let whisper = Context.packageDirectory + "/Vendor/whisper"

var whisperLinker: [LinkerSetting] = [
    .unsafeFlags(["-L\(whisper)/lib"]),
    .linkedLibrary("whisper"),
    .linkedLibrary("ggml"),
]
#if os(macOS)
whisperLinker += [
    .linkedLibrary("ggml-metal"),
    .linkedLibrary("ggml-blas"),
    .linkedLibrary("ggml-cpu"),
    .linkedLibrary("ggml-base"),
    .linkedLibrary("c++"),
    .linkedFramework("Accelerate"),
    .linkedFramework("Foundation"),
    .linkedFramework("Metal"),
    .linkedFramework("MetalKit"),
]
#else
whisperLinker += [
    .linkedLibrary("ggml-cpu"),
    .linkedLibrary("ggml-base"),
    .linkedLibrary("stdc++"),
    .linkedLibrary("m"),
]
#endif

var targets: [Target] = [
    // Plain logic. No microphone, no user interface, no speech model.
    .target(name: "MundartCore"),
    .target(
        name: "WhisperShim",
        cSettings: [.unsafeFlags(["-I\(whisper)/include"])],
        linkerSettings: whisperLinker
    ),
    .target(name: "MundartEngine", dependencies: ["WhisperShim", "MundartCore"]),
    .executableTarget(name: "mundart-cli", dependencies: ["MundartEngine", "MundartCore"]),
    .testTarget(name: "MundartCoreTests", dependencies: ["MundartCore"]),
    .testTarget(name: "MundartEngineTests", dependencies: ["MundartEngine"]),
]
#if os(macOS)
targets.append(.executableTarget(name: "MundartDiktat", dependencies: ["MundartEngine", "MundartCore"]))
#endif

let package = Package(
    name: "mundart-diktat",
    platforms: [.macOS(.v14)],
    targets: targets,
    swiftLanguageModes: [.v5]
)
