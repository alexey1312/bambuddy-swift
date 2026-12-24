#if os(iOS) || os(macOS) || os(Android)
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    /// The tour of the app. The marked tab at the bottom shows where a person finds each function.
    struct TourView: View {
        static let wordsHeight = 190.0

        let store: TourStore
        @State var shape: WindowShape?
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        var state: TourState {
            store.state
        }

        var body: some View {
            Group {
                if let shape, shape.page != .column {
                    WindowReader { parts($0) }
                } else {
                    column
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .readsWindow { shape = $0 }
            .background(Color.app(.group))
            #if os(iOS)
                .sensoryFeedback(.selection, trigger: state.page)
                .sensoryFeedback(.impact, trigger: state.isPaused)
            #endif
        }

        var column: some View {
            VStack(spacing: Space.regular) {
                top
                GeometryReader { area in
                    ScrollView {
                        VStack(spacing: Space.section) {
                            stage(in: area.size, wordsHeight: Self.wordsHeight)
                            words.padding(.horizontal, Space.huge)
                        }
                        .readable(480)
                        .frame(minHeight: area.size.height)
                    }
                    #if !os(Android)
                    .scrollClipDisabled()
                    #endif
                }
                tabs
                buttons.padding(.horizontal, Space.huge).readable(480)
            }
            .padding(.vertical, Space.regular)
        }

        /// The scene is on one side of the fold, and the words with the buttons are on the other side.
        @ViewBuilder func parts(_ shape: WindowShape) -> some View {
            switch shape.page {
            case let .sides(first, gap):
                HStack(spacing: 0) {
                    scene(CGSize(width: first, height: shape.size.height)).frame(width: first)
                    Color.clear.frame(width: gap)
                    side(showsTabs: true)
                }
            case let .stacked(first, gap):
                VStack(spacing: 0) {
                    scene(CGSize(width: shape.size.width, height: first)).frame(height: first)
                    Color.clear.frame(height: gap)
                    side(showsTabs: true)
                }
            case .low, .column:
                // The row of sections needs its full width.
                let width = min(shape.size.width / 2, shape.size.width - 384)
                HStack(spacing: 0) {
                    scene(CGSize(width: width, height: shape.size.height)).frame(width: width)
                    side(showsTabs: shape.size.height >= 400)
                }
            }
        }

        func scene(_ area: CGSize) -> some View {
            stage(in: area, wordsHeight: 0).frame(maxWidth: .infinity, maxHeight: .infinity)
        }

        func side(showsTabs: Bool) -> some View {
            VStack(spacing: Space.medium) {
                top
                ScrollView {
                    words.padding(.horizontal, Space.regular)
                }
                if showsTabs {
                    tabs
                }
                buttons.padding(.horizontal, Space.regular).readable(480)
            }
            .padding(.vertical, Space.medium)
            .frame(maxWidth: .infinity)
        }

        var tabs: some View {
            TourTabs(section: state.page.section).opacity(state.page == .start ? 0 : 1)
        }

        /// The steps are layers of the print: each page adds one.
        var top: some View {
            HStack(spacing: Space.regular) {
                HStack(spacing: Space.tiny) {
                    ForEach(state.pages) { page in
                        Capsule().fill(Color.app(isDone(page) ? .accent : .divider)).frame(height: 5)
                    }
                }
                .animation(reduceMotion ? nil : .easeOut(duration: Motion.roll), value: state.page)
                #if !os(Android)
                    .accessibilityElement(children: .ignore)
                #endif
                    .accessibilityLabel(
                        Text(L("Step %1 of %2", String(state.index + 1), String(state.pages.count))),
                    )
                Button { store.send(.close) } label: {
                    Text(L("Skip")).role(.label, .muted).frame(minHeight: Target.height)
                }
                .pressable()
                .opacity(state.isLast ? 0 : 1)
                .disabled(state.isLast)
            }
            .padding(.horizontal, Space.huge)
            .readable(480)
        }

        /// The scene uses the room that the text leaves.
        func stage(in area: CGSize, wordsHeight: Double) -> some View {
            let room = min((area.height - wordsHeight) / TourStage.size.height, area.width / TourStage.size.width)
            let scale = min(max(room, 0.7), 1.2)
            return TourStage(page: state.page, isPaused: state.isPaused) { store.send(.togglePause) }
                .scaleEffect(scale)
                .frame(height: TourStage.size.height * scale)
                .wholeArea()
                .gesture(swipe)
        }

        var words: some View {
            VStack(spacing: Space.small) {
                Text(state.page.title).role(.screen).lineLimit(nil).fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(state.page.explanation).role(.body, .muted)
                if state.page == .start, let page = Product.serverPage {
                    Link(destination: page) {
                        Text(L("What is Bambuddy?")).role(.label, .accent).frame(minHeight: Target.height)
                    }
                }
            }
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
            .id(state.page)
            .transition(.opacity)
            .animation(reduceMotion ? nil : .easeOut(duration: Motion.roll), value: state.page)
        }

        @ViewBuilder var buttons: some View {
            if state.page == .start {
                VStack(spacing: Space.medium) {
                    PillButton(title: L("Connect my server")) { store.send(.next) }
                    PillButton(title: L("Try the demo"), icon: .play, kind: .normal) { store.send(.startDemo) }
                }
            } else {
                HStack(spacing: Space.medium) {
                    if state.index > 0 {
                        PillButton(title: L("Back"), kind: .normal) { store.send(.back) }
                    }
                    PillButton(title: next) { store.send(.next) }
                    #if os(macOS)
                        .keyboardShortcut(.defaultAction)
                    #endif
                }
            }
        }

        var next: String {
            if state.isLast {
                L("Done")
            } else if state.index == 0 {
                L("Show me")
            } else {
                L("Next")
            }
        }

        var swipe: some Gesture {
            DragGesture(minimumDistance: 30).onEnded { drag in
                guard abs(drag.translation.width) > max(60, abs(drag.translation.height)) else { return }
                if drag.translation.width > 0 {
                    store.send(.back)
                } else if !state.isLast {
                    store.send(.next)
                }
            }
        }

        func isDone(_ page: TourPage) -> Bool {
            (state.pages.firstIndex(of: page) ?? 0) <= state.index
        }
    }

    /// The tabs of the app. The mark moves to the section of the page.
    struct TourTabs: View {
        let section: AppSection?
        @Environment(\.accessibilityReduceMotion) var reduceMotion

        var body: some View {
            HStack(spacing: 0) {
                ForEach(AppSection.allCases) { item in
                    let isHere = item == section
                    VStack(spacing: Space.tiny) {
                        IconView(item.icon).role(.heading, isHere ? .onPrimary : .muted)
                            .frame(width: 60, height: 36)
                            .background(Color.app(isHere ? .accent : .base))
                            .clipShape(Capsule())
                            .scaleEffect(isHere ? 1.08 : 1)
                        Text(item.word).role(.small, isHere ? .accent : .muted).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.vertical, Space.medium)
            .padding(.horizontal, Space.small)
            .background(Color.app(.base))
            .clipShape(RoundedRectangle(cornerRadius: Radius.card))
            .padding(.horizontal, Space.regular)
            .readable(480)
            .animation(reduceMotion ? nil : .spring(duration: Motion.roll, bounce: 0.3), value: section)
            .accessibilityHidden(true)
        }
    }

    extension TourPage {
        var title: String {
            switch self {
            case .welcome: L("Follow one print")
            case .models: L("Choose a model")
            case .queue: L("Put it in the queue")
            case .printers: L("Watch it print")
            case .filament: L("Know your filament")
            case .history: L("Look back")
            case .outside: L("Close the app")
            case .start: L("Connect your workshop")
            }
        }

        var explanation: String {
            switch self {
            case .welcome: L("It shows you where everything is. The way takes less than a minute.")
            case .models: L("Here are the files of your server and the site of MakerWorld.")
            case .queue: L("Here you see what prints next. Change the order and start a job.")
            case .printers: L("Here are the camera, the temperatures and the control. Try the pause button.")
            case .filament: L("Here are all your spools. The app marks a spool that is almost empty.")
            case .history: L("Here is each old print. Print it again, or look at your statistics.")
            case .outside: L(
                    "The Lock Screen shows the progress. Switch on the messages in the settings to know about the end.",
                )
            case .start: L("The app needs your own Bambuddy server. It is a free program for a computer or a NAS.")
            }
        }
    }
#endif
