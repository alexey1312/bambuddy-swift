#if os(iOS) || os(macOS) || os(Android)
    import BambuddyAPI
    import BambuddyCore
    import Foundation
    import LayerbayDesign
    import SwiftUI

    extension Project.Status {
        var word: String {
            switch self {
            case .active: L("Active")
            case .completed: L("Complete")
            case .archived: L("In the archive")
            }
        }
    }

    extension Project.Priority {
        var word: String {
            switch self {
            case .low: L("Low")
            case .normal: L("Normal")
            case .high: L("High")
            case .urgent: L("Urgent")
            }
        }
    }

    /// A day without a time. The server keeps it without a time zone.
    enum ProjectDay {
        static func date(_ day: String?) -> Date? {
            let numbers = (day ?? "").split(separator: "-").compactMap { Int($0) }
            guard numbers.count == 3 else { return nil }
            // At noon, a change of the clock does not move the day.
            return Calendar.current.date(from: DateComponents(
                year: numbers[0], month: numbers[1], day: numbers[2], hour: 12,
            ))
        }

        static func text(_ date: Date) -> String {
            let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
            return [parts.year ?? 0, parts.month ?? 0, parts.day ?? 0]
                .map { $0 < 10 ? "0\($0)" : String($0) }.joined(separator: "-")
        }

        static func isLate(_ project: Project) -> Bool {
            guard project.status == .active, let day = project.dueDay else { return false }
            return day < text(Date())
        }
    }

    extension Project {
        /// The numbers in one line, for example "6 of 10".
        var progressText: String {
            if let progress {
                return L("%1 of %2", String(progress.done), String(progress.goal))
            }
            return L("Prints: %1", String(max(prints - failed, 0)))
        }

        /// From 0 to 1; nil without a goal.
        var part: Double? {
            progress.map { min(Double($0.done) / Double($0.goal), 1) }
        }
    }

    /// How much of a project is ready.
    struct ProjectBar: View {
        let part: Double
        var isOver = false

        var body: some View {
            GeometryReader { area in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.app(.well))
                    Capsule().fill(Color.app(isOver ? .warning : .accent))
                        .frame(width: part > 0 ? max(area.size.width * part, 8) : 0)
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
        }
    }

    /// The picture of the project, or its newest print, or its color.
    struct ProjectPicture: View {
        let project: Project
        let images: ImageLibrary
        let size: Double

        var picture: ImageLibrary.Picture? {
            project.image.map { .project(project.id, name: $0) } ?? project.previews.first.map { .archive($0) }
        }

        var body: some View {
            if let picture {
                PrintPicture(picture, images: images, size: size)
            } else {
                Circle().fill(Color(filament: project.color ?? "9AA1A8"))
                    .overlay { Circle().stroke(Color.app(.muted), lineWidth: 1) }
                    .frame(width: size / 2, height: size / 2)
                    .frame(width: size, height: size)
                    .accessibilityHidden(true)
            }
        }
    }

    /// The things that a person makes, with their prints and parts.
    struct ProjectsView: View {
        let main: MainModel
        let isWide: Bool
        let zoom: ZoomSpace
        let places: ScrollPlaces
        let store: ProjectsStore
        let mainStore: MainStore

        init(main: MainModel, isWide: Bool, zoom: ZoomSpace, places: ScrollPlaces) {
            self.main = main
            self.isWide = isWide
            self.zoom = zoom
            self.places = places
            store = Store.of(main.projects)
            mainStore = Store.of(main)
        }

        var state: ProjectsState {
            store.state
        }

        var body: some View {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Space.medium) {
                    ConnectionNotes(store: mainStore)
                    if let error = state.lateError ?? state.listError {
                        Banner(text: error.message, tone: .danger)
                    } else if !state.hasLoaded {
                        ProgressView().frame(maxWidth: .infinity).padding(Space.section)
                    }
                    if state.hasLoaded, state.projects.isEmpty {
                        EmptyNote(
                            icon: .layers, title: L("No projects"),
                            text: L("A project keeps the prints and the parts of one thing together."),
                            button: state.rights.creates ? L("New project") : nil,
                        ) { store.send(.newProject) }
                    } else if state.hasLoaded {
                        if state.projects.contains(where: { $0.status != .active }) {
                            filter
                        }
                        if state.visible.isEmpty {
                            Text(L("No active projects")).role(.detail, .muted)
                                .frame(maxWidth: .infinity).padding(Space.section)
                        }
                        ForEach(state.visible) { project in
                            row(project)
                        }
                    }
                    ProjectTemplates(store: store, images: main.images)
                }
                .column()
            }
            .keepsScroll("projects", in: places)
            .refreshable { store.send(.refresh) }
        }

        var filter: some View {
            Picker(L("Projects"), selection: Binding(
                get: { state.showsAll }, set: { store.send(.showAll($0)) },
            )) {
                Text(L("Active")).tag(false)
                Text(L("All")).tag(true)
            }
            .pickerStyle(.segmented)
            .labelsHidden()
        }

        func row(_ project: Project) -> some View {
            Button { store.send(.open(project.id)) } label: {
                HStack(spacing: Space.medium) {
                    ProjectPicture(project: project, images: main.images, size: 64)
                    VStack(alignment: .leading, spacing: Space.tiny) {
                        Text(project.name).role(.label).lines(2).multilineTextAlignment(.leading)
                        Text(Words.list(
                            project.progressText, state.parent(of: project).map { L("in “%1”", $0.name) },
                            project.status == .active ? nil : project.status.word,
                            project.status == .active
                                ? ProjectDay.date(project.dueDay).map { L("until %1", Words.day($0)) } : nil,
                        ))
                        .role(.detail, ProjectDay.isLate(project) ? .danger : .muted)
                        .multilineTextAlignment(.leading)
                        if let part = project.part {
                            ProjectBar(part: part)
                        }
                    }
                    Spacer(minLength: 0)
                    IconView(.chevron).role(.small, .muted)
                }
                .card(padding: Space.medium)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.card)
                        .selectionStroke(isWide && state.opened == project.id)
                }
                .spokenAsOne()
            }
            .pressable()
            .zoomSource(project.id, in: zoom)
        }
    }
#endif
