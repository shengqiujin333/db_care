import SwiftUI

@main
struct AiShouHuApp: App {
    @StateObject private var appState = AppState()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(appState)
                .accentColor(BrandPalette.primary)
                .onAppear {
                    WindowTapSilencer.shared.install {
                        appState.alarms.silence(.userTap)
                    }
                }
        }
        .onChange(of: scenePhase) { phase in
            if phase == .active {
                appState.refreshPermissions()
                appState.localData.refreshGuardStatus()
                if appState.isPrivacyAccepted {
                    appState.activateCloudServices()
                }
            } else {
                appState.deactivateCloudServices()
            }
        }
    }
}

struct RootView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        Group {
            if appState.isPrivacyAccepted {
                MainTabView()
            } else {
                PrivacyConsentView()
            }
        }

    }
}
