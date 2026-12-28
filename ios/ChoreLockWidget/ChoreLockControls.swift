import AppIntents
import SwiftUI
import WidgetKit

@available(iOS 18.0, *)
struct ChoreLockSweepControl: ControlWidget {
    static let kind = "com.LocalValue05X.chorelock.control.sweep"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: StartSweepIntent()) {
                Label("Start Sweep", systemImage: "timer")
            }
        }
        .displayName("Start Clutter Sweep")
        .description("Starts today's ChoreLock clutter sweep timer.")
    }
}

@available(iOS 18.0, *)
struct ChoreLockHomeControl: ControlWidget {
    static let kind = "com.LocalValue05X.chorelock.control.home"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: ManualHomeIntent()) {
                Label("I'm Home", systemImage: "house.fill")
            }
        }
        .displayName("ChoreLock: I'm Home")
        .description("Checks you in at home in ChoreLock.")
    }
}

@available(iOS 18.0, *)
struct ChoreLockOffDayControl: ControlWidget {
    static let kind = "com.LocalValue05X.chorelock.control.offday"

    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: Self.kind) {
            ControlWidgetButton(action: TakeOffDayIntent()) {
                Label("Off Day", systemImage: "sun.max.fill")
            }
        }
        .displayName("ChoreLock: Off Day")
        .description("Activates one Home Off-Day pass (essentials still apply).")
    }
}
