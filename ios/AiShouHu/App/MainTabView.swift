import SwiftUI

/// 三页签壳：首页 / 设定 / 我的（与 Android BottomNavigationView 对齐）。
struct MainTabView: View {
    @EnvironmentObject private var appState: AppState

    var body: some View {
        TabView(selection: $appState.selectedTab) {
            NavigationView {
                HomeView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("首页", systemImage: "house.fill")
            }
            .tag(0)

            NavigationView {
                SettingsView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("设定", systemImage: "slider.horizontal.3")
            }
            .tag(1)

            NavigationView {
                ProfileView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("我的", systemImage: "person.crop.circle")
            }
            .tag(2)
        }
        .accentColor(BrandPalette.primary)
    }
}
