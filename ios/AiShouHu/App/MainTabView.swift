import SwiftUI

/// 三页签壳：首页 / 设定 / 我的（与 Android BottomNavigationView 对齐）。
struct MainTabView: View {
    var body: some View {
        TabView {
            NavigationView {
                HomeView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("首页", systemImage: "house.fill")
            }

            NavigationView {
                SettingsView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("设定", systemImage: "slider.horizontal.3")
            }

            NavigationView {
                ProfileView()
            }
            .navigationViewStyle(StackNavigationViewStyle())
            .tabItem {
                Label("我的", systemImage: "person.crop.circle")
            }
        }
        .accentColor(BrandPalette.primary)
    }
}
