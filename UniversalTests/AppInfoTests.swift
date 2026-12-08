import Testing
@testable import Universal

struct AppInfoTests {
    @Test func readsValuesFromInfoDictionary() {
        let info = AppInfo(infoDictionary: [
            "CFBundleDisplayName": "Universal",
            "CFBundleName": "UniversalBundle",
            "CFBundleShortVersionString": "1.2",
            "CFBundleVersion": "34",
        ])

        #expect(info == AppInfo(name: "Universal", version: "1.2", build: "34"))
    }

    @Test func fallsBackToBundleNameWithoutDisplayName() {
        let info = AppInfo(infoDictionary: ["CFBundleName": "UniversalBundle"])

        #expect(info.name == "UniversalBundle")
    }

    @Test func usesDefaultsForAnEmptyDictionary() {
        let info = AppInfo(infoDictionary: [:])

        #expect(info == AppInfo(name: "App", version: "0.0", build: "0"))
    }

    @Test func formatsVersionDescription() {
        let info = AppInfo(name: "Universal", version: "1.0", build: "7")

        #expect(info.versionDescription == "Version 1.0 (7)")
    }

    @Test func runningAppHasItsName() {
        #expect(AppInfo.current.name == "Universal-01")
    }
}
