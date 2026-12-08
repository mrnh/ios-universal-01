import Foundation

/// Name and version of the running app, read from its Info.plist.
struct AppInfo: Equatable, Sendable {
    let name: String
    let version: String
    let build: String

    /// Text such as "Version 1.0 (1)".
    var versionDescription: String {
        "Version \(version) (\(build))"
    }

    init(name: String, version: String, build: String) {
        self.name = name
        self.version = version
        self.build = build
    }

    /// Reads the values from an Info.plist dictionary, with fallbacks for missing keys.
    init(infoDictionary: [String: Any]) {
        self.init(
            name: infoDictionary["CFBundleDisplayName"] as? String
                ?? infoDictionary["CFBundleName"] as? String
                ?? "App",
            version: infoDictionary["CFBundleShortVersionString"] as? String ?? "0.0",
            build: infoDictionary["CFBundleVersion"] as? String ?? "0"
        )
    }

    static let current = AppInfo(infoDictionary: Bundle.main.infoDictionary ?? [:])
}
