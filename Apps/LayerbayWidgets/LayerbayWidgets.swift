import LayerbayWidget
import SwiftUI
import WidgetKit

@main
struct LayerbayWidgets: WidgetBundle {
    var body: some Widget {
        PrintersWidget()
        #if os(iOS)
            PrintActivityWidget()
            LightControl()
            PauseControl()
        #endif
    }
}
