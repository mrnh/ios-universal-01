import Foundation
import Testing

/// Checks that the home screen widget extension ships inside the app.
struct WidgetExtensionTests {
    private var widgetBundle: Bundle? {
        guard let plugIns = Bundle.main.builtInPlugInsURL else { return nil }
        return Bundle(url: plugIns.appendingPathComponent("UniversalWidget.appex"))
    }

    @Test func widgetExtensionIsEmbedded() throws {
        let bundle = try #require(widgetBundle)
        let appID = try #require(Bundle.main.bundleIdentifier)
        #expect(bundle.bundleIdentifier == "\(appID).widget")
    }

    @Test func widgetExtensionUsesWidgetKitExtensionPoint() throws {
        let bundle = try #require(widgetBundle)
        let nsExtension = try #require(bundle.object(forInfoDictionaryKey: "NSExtension") as? [String: Any])
        #expect(nsExtension["NSExtensionPointIdentifier"] as? String == "com.apple.widgetkit-extension")
    }

    @Test func widgetExtensionMatchesAppVersion() throws {
        let bundle = try #require(widgetBundle)
        for key in ["CFBundleShortVersionString", "CFBundleVersion"] {
            #expect(bundle.object(forInfoDictionaryKey: key) as? String
                == Bundle.main.object(forInfoDictionaryKey: key) as? String)
        }
    }
}
