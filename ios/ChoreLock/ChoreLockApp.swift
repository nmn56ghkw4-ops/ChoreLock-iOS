import SwiftUI
import UIKit

final class ChoreLockAppDelegate: NSObject, UIApplicationDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Synchronously instantiate CoreLocation geofence delegate before returning so iOS delivers
        // pending didEnterRegion/didExitRegion events immediately on cold background launches.
        MainActor.assumeIsolated {
            _ = LocationGeofenceManager.shared
            NotificationManager.shared.configureDelegateAndCategories()
        }
        return true
    }
}

@main
struct ChoreLockApp: App {
    @UIApplicationDelegateAdaptor(ChoreLockAppDelegate.self) private var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}
