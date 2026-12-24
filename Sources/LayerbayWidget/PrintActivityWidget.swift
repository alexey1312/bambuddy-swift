#if os(iOS)
    import ActivityKit
    import BambuddyCore
    import LayerbayDesign
    import LayerbayUI
    import SwiftUI
    import WidgetKit

    /// The Lock Screen and the Dynamic Island.
    public struct PrintActivityWidget: Widget {
        public init() {}

        public var body: some WidgetConfiguration {
            ActivityConfiguration(for: PrintAttributes.self) { context in
                LivePrintView(
                    print: context.attributes.print(context.state),
                    date: context.state.date,
                    isStale: context.isStale,
                )
                .language(context.attributes.language)
                .activityBackgroundTint(Color.app(.base))
                .widgetURL(PrinterLink.url(context.attributes.printerID))
            } dynamicIsland: { context in
                let print = context.attributes.print(context.state)
                return DynamicIsland {
                    DynamicIslandExpandedRegion(.leading) {
                        LayerStack(progress: print.progress, color: print.color, size: 52)
                    }
                    DynamicIslandExpandedRegion(.trailing) {
                        Text("\(print.progress)%").font(.title2.bold()).monospacedDigit()
                    }
                    DynamicIslandExpandedRegion(.center) {
                        Text(print.job).font(.headline).lineLimit(1)
                    }
                    DynamicIslandExpandedRegion(.bottom) {
                        VStack(spacing: Space.small) {
                            ProgressBar(progress: print.progress, color: print.color)
                            HStack {
                                Text(context.isStale ? L("Open the app to see the result") : print.headline)
                                Spacer(minLength: Space.small)
                                Text(print.printerName).foregroundStyle(.secondary)
                            }
                            .font(.subheadline).lineLimit(1)
                        }
                        .language(context.attributes.language)
                    }
                } compactLeading: {
                    LayerStack(progress: print.progress, color: print.color, size: 22)
                } compactTrailing: {
                    Text("\(print.progress)%").monospacedDigit()
                } minimal: {
                    LayerStack(progress: print.progress, color: print.color, size: 20)
                }
                .widgetURL(PrinterLink.url(context.attributes.printerID))
                .keylineTint(Color(filament: print.color))
            }
        }
    }
#endif
