import SwiftUI

struct ContentView: View {
    let appInfo: AppInfo

    init(appInfo: AppInfo = .current) {
        self.appInfo = appInfo
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.system(size: 56))
                .foregroundStyle(.tint)
            Text(appInfo.name)
                .font(.largeTitle.bold())
            Text(appInfo.versionDescription)
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .padding()
    }
}

#Preview {
    ContentView(appInfo: AppInfo(name: "Universal-01", version: "1.0", build: "1"))
}
