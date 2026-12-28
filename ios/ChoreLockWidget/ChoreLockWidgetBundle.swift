import SwiftUI
import WidgetKit

@main
struct ChoreLockWidgetBundle: WidgetBundle {
    var body: some Widget {
        ChoreLockWidget()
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
