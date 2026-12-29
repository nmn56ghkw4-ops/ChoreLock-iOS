import SwiftUI
import WidgetKit

@main
struct ChoreLockWidgetBundle: WidgetBundle {
    var body: some Widget {
        ChoreLockWidget()
        ChoreLockWidget(pinned: "chores")
        ChoreLockWidget(pinned: "life")
        ChoreLockWidget(pinned: "shop")
        ChoreLockLockScreenWidget()
        DailyChoresLiveActivityWidget()
        StoreShoppingLiveActivityWidget()
        if #available(iOS 18.0, *) {
            ChoreLockSweepControl()
            ChoreLockHomeControl()
            ChoreLockOffDayControl()
        }
    }
}
