// swift-tools-version: 6.0
import Foundation
import PackageDescription

// On machines with only Command Line Tools installed (no Xcode), SwiftPM does
// not add the CLT frameworks directory to the compiler's framework search
// paths, so the test target cannot `import Testing`. Detect that layout and add
// the framework search path plus an rpath for `Testing.framework` and
// `lib_TestingInterop.dylib`. On Xcode installations these flags are skipped
// and SwiftPM's default handling applies.
let cltFrameworksPath = "/Library/Developer/CommandLineTools/Library/Developer/Frameworks"
let cltTestingModule = cltFrameworksPath + "/Testing.framework/Versions/A/Modules/Testing.swiftmodule"
let cltLibPath = "/Library/Developer/CommandLineTools/Library/Developer/usr/lib"
let usesCommandLineToolsOnly =
    FileManager.default.fileExists(atPath: cltTestingModule)
    && !FileManager.default.fileExists(atPath: "/Applications/Xcode.app")

let testSwiftSettings: [SwiftSetting] = usesCommandLineToolsOnly
    ? [.unsafeFlags(["-F", cltFrameworksPath])]
    : []

let testLinkerSettings: [LinkerSetting] = usesCommandLineToolsOnly
    ? [.unsafeFlags([
        "-F", cltFrameworksPath,
        "-framework", "Testing",
        "-Xlinker", "-rpath", "-Xlinker", cltFrameworksPath,
        "-Xlinker", "-rpath", "-Xlinker", cltLibPath
    ])]
    : []

let package = Package(
    name: "InvestEasyCore",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(name: "InvestEasyCore", targets: ["InvestEasyCore"])
    ],
    targets: [
        .target(
            name: "InvestEasyCore",
            path: "Sources/InvestEasyCore"
        ),
        .testTarget(
            name: "InvestEasyCoreTests",
            dependencies: ["InvestEasyCore"],
            path: "Tests/InvestEasyCoreTests",
            swiftSettings: testSwiftSettings,
            linkerSettings: testLinkerSettings
        )
    ]
)
