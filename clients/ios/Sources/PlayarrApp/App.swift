import PlayarrKit
import SwiftUI

@main
struct PlayarrApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var environment = AppEnvironment()
    @StateObject private var localization = PlayarrLocalizationStore()

    var body: some Scene {
        WindowGroup {
            RootView(environment: environment)
                .environment(environment)
                .environmentObject(localization)
                .environment(\.locale, localization.locale)
                .task { appDelegate.downloadEngine = environment.downloadRepository.engine }
        }
    }
}
