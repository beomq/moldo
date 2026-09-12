import WidgetKit
import SwiftUI

@main
struct TimerWidgetBundle: WidgetBundle {
    var body: some Widget {
        MoldoHomeWidget()
        TimerWidget()
    }
}
