#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import LayerbayDesign
    import SwiftUI

    extension ProjectEvent {
        var word: String {
            switch kind {
            case .created: L("The project is new")
            case .completed: L("The print is complete")
            case .failed: L("The print failed")
            case .started: L("The print started")
            case .queued: L("Added to the queue")
            case nil: title
            }
        }
    }

    /// The plan of a project: money, sub-projects, queue and past.
    extension ProjectDetailView {
        /// The events that the page shows first.
        static let newestEvents = 5

        // MARK: Money

        @ViewBuilder var costs: some View {
            if let costs = project.costs, costs.total > 0 || project.budget != nil {
                block(L("Costs")) {
                    VStack(alignment: .leading, spacing: 0) {
                        AdaptiveRow(spacing: Space.medium) {
                            Text(money(costs.total)).role(.value).steadyDigits()
                            Spacer(minLength: 0)
                            if let budget = project.budget {
                                Text(L("Budget: %1", money(budget))).role(.detail, .muted).steadyDigits()
                            }
                        }
                        if let budget = project.budget, budget > 0 {
                            ProjectBar(part: min(costs.total / budget, 1), isOver: costs.total > budget)
                                .padding(.vertical, Space.small)
                            if costs.total > budget {
                                StatusLabel(
                                    word: L("%1 above the budget", money(costs.total - budget)), tone: .warning,
                                )
                            }
                        }
                        cost(L("Filament"), costs.filament)
                        cost(L("Electricity"), costs.energy)
                        cost(L("Wear of the printer"), costs.wear)
                        cost(L("Parts to get"), costs.parts)
                        if !state.children.isEmpty {
                            Text(L("With the sub-projects.")).role(.detail, .muted)
                        }
                    }
                    .card(padding: Space.regular)
                }
            }
        }

        @ViewBuilder func cost(_ name: String, _ value: Double) -> some View {
            if value > 0 {
                FactRow(name: name, value: money(value))
            }
        }

        func money(_ value: Double) -> String {
            Words.money(value, state.plan.currency)
        }

        // MARK: Sub-projects

        @ViewBuilder var parentLink: some View {
            if let parent = state.parent {
                Button { store.send(.open(parent.id)) } label: {
                    HStack(spacing: Space.tiny) {
                        IconView(.layers).role(.detail, .accent)
                        Text(L("Part of “%1”", parent.name)).role(.detail, .accent).multilineTextAlignment(.leading)
                    }
                    .frame(minHeight: Target.height)
                    .wholeArea()
                }
                .pressable()
            }
        }

        @ViewBuilder var children: some View {
            if !state.children.isEmpty {
                block(L("Sub-projects")) {
                    ForEach(state.children) { child in
                        Button { store.send(.open(child.id)) } label: { row(child) }
                            .pressable()
                    }
                }
            }
        }

        func row(_ child: Project) -> some View {
            HStack(spacing: Space.medium) {
                ProjectPicture(project: child, images: main.images, size: 48)
                VStack(alignment: .leading, spacing: Space.tiny) {
                    Text(child.name).role(.label).lines(2).multilineTextAlignment(.leading)
                    Text(Words.list(child.progressText, child.status == .active ? nil : child.status.word))
                        .role(.detail, .muted)
                    if let part = child.part {
                        ProjectBar(part: part)
                    }
                }
                Spacer(minLength: 0)
                IconView(.chevron).role(.small, .muted)
            }
            .card(padding: Space.medium)
            .spokenAsOne()
        }

        // MARK: Queue

        @ViewBuilder var queue: some View {
            if let items = state.plan.queue, !items.isEmpty {
                block(L("In the queue")) {
                    ForEach(items) { item in
                        Button { store.send(.openQueue) } label: { row(item) }
                            .pressable()
                    }
                }
            }
        }

        func row(_ item: QueueItem) -> some View {
            HStack(spacing: Space.medium) {
                PrintPicture(item.source, images: main.images, size: 48)
                VStack(alignment: .leading, spacing: 0) {
                    Text(item.name).role(.label).lines(2).multilineTextAlignment(.leading)
                    Text(Words.list(
                        item.status == .printing ? L("Now printing") : nil, item.printerName,
                        item.seconds.map { Words.duration(seconds: $0) },
                    ))
                    .role(.detail, .muted).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 0)
                IconView(.chevron).role(.small, .muted)
            }
            .card(padding: Space.medium)
            .spokenAsOne()
        }

        // MARK: Past

        @ViewBuilder var events: some View {
            if let events = state.plan.events, !events.isEmpty {
                let shown = state.showsAllEvents ? events : Array(events.prefix(Self.newestEvents))
                block(L("What happened")) {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(0 ..< shown.count, id: \.self) { index in
                            AdaptiveRow(alignment: .firstTextBaseline, spacing: Space.medium) {
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(shown[index].word).role(
                                        .detail,
                                        shown[index].kind == .failed ? .danger : .text,
                                    )
                                    if let name = shown[index].name {
                                        Text(name).role(.small, .muted).lines(1)
                                    }
                                }
                                Spacer(minLength: 0)
                                Text(Words.moment(shown[index].date)).role(.small, .muted).steadyDigits()
                            }
                            .padding(.vertical, Space.small)
                            .spokenAsOne()
                        }
                        if shown.count < events.count {
                            QuietButton(L("Show more")) { store.send(.showAllEvents) }
                        }
                    }
                    .card(padding: Space.regular)
                }
            }
        }
    }

    extension QueueItem {
        /// The old print or the file that this item comes from.
        var source: ImageLibrary.Picture? {
            archiveID.map { .archive($0) } ?? fileID.map { .file($0) }
        }
    }
#endif
