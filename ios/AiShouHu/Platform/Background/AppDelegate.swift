import UIKit

/// AppDelegate 只做 BGTaskScheduler 的启动期注册与进入后台调度；
/// 报告数据/缓存仍由 ReportCoordinator 统一管理。
final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        ReportCoordinator.shared.registerBackgroundTasks()
        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        ReportCoordinator.shared.onBackground()
    }
}
