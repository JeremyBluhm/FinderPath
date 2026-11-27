// swift-tools-version: 5.9
import PackageDescription
let package = Package(name: "FinderPath", platforms: [.macOS(.v13)], products: [.executable(name: "FinderPath", targets: ["FinderPath"])], targets: [.target(name: "FinderPathCore"), .executableTarget(name: "FinderPath", dependencies: ["FinderPathCore"]), .testTarget(name: "FinderPathCoreTests", dependencies: ["FinderPathCore"])])
