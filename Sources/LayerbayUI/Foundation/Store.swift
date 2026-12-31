import BambuddyCore
import Observation
import ReflexKit
#if os(Android)
    import SkipFuse
#endif

/// Connects a model of the core to SwiftUI. It holds a copy of the state and passes the actions on.
///
/// A model has one store for its life: `Store.of(model)` gives the same one each time.
@MainActor
@Observable
public final class Store<State: Equatable & Sendable, Action: Sendable, Message: Sendable> {
    public private(set) var state: State
    @ObservationIgnored private weak var model: ScreenModel<State, Action, Message>?

    private init(_ model: ScreenModel<State, Action, Message>) {
        self.model = model
        state = model.state
    }

    public func send(_ action: Action) {
        model?.send(action)
    }

    public static func of(_ model: ScreenModel<State, Action, Message>) -> Store {
        if let store = model.attachment as? Store {
            return store
        }
        let store = Store(model)
        model.attachment = store
        model.onChange = { [weak store, weak model] in
            if let model {
                store?.state = model.state
            }
        }
        return store
    }
}

public typealias AppStore = Store<AppState, AppAction, AppMessage>
public typealias PairingStore = Store<PairingState, PairingAction, PairingMessage>
public typealias ConnectionStore = Store<ConnectionState, ConnectionAction, ConnectionMessage>
public typealias TailnetStore = Store<TailnetState, TailnetAction, TailnetMessage>
public typealias TourStore = Store<TourState, TourAction, TourMessage>
public typealias MainStore = Store<MainState, MainAction, MainMessage>
public typealias PrinterListStore = Store<PrinterListState, PrinterListAction, PrinterListMessage>
public typealias PrinterDetailStore = Store<PrinterDetailState, PrinterDetailAction, PrinterDetailMessage>
public typealias AccountStore = Store<AccountState, AccountAction, AccountMessage>
public typealias PrinterSetupStore = Store<PrinterSetupState, PrinterSetupAction, PrinterSetupMessage>
public typealias WatchStore = Store<WatchState, WatchAction, WatchMessage>
public typealias CameraStore = Store<CameraState, CameraAction, CameraMessage>
public typealias StatisticsStore = Store<StatisticsState, StatisticsAction, StatisticsMessage>
public typealias PrinterCareStore = Store<PrinterCareState, PrinterCareAction, PrinterCareMessage>
public typealias CalibrationStore = Store<CalibrationState, CalibrationAction, CalibrationMessage>
public typealias FirmwareStore = Store<FirmwareState, FirmwareAction, FirmwareMessage>
public typealias VirtualPrinterStore = Store<VirtualPrinterState, VirtualPrinterAction, VirtualPrinterMessage>
public typealias LibraryStore = Store<LibraryState, LibraryAction, LibraryMessage>
public typealias PrintStartStore = Store<PrintStartState, PrintStartAction, PrintStartMessage>
public typealias LayersStore = Store<LayersState, LayersAction, LayersMessage>
public typealias QueueStore = Store<QueueState, QueueAction, QueueMessage>
public typealias ArchiveStore = Store<ArchiveState, ArchiveAction, ArchiveMessage>
public typealias StockStore = Store<StockState, StockAction, StockMessage>
public typealias ProjectsStore = Store<ProjectsState, ProjectsAction, ProjectsMessage>
public typealias ProjectFormStore = Store<ProjectFormState, ProjectFormAction, ProjectFormMessage>
public typealias PrintProjectStore = Store<PrintProjectState, PrintProjectAction, PrintProjectMessage>
public typealias ProjectTransferStore = Store<
    ProjectTransferState, ProjectTransferAction, ProjectTransferMessage
>
public typealias UploadStore = Store<UploadState, UploadAction, UploadMessage>
public typealias ScanStore = Store<ScanState, ScanAction, ScanMessage>
public typealias SlotStore = Store<SlotState, SlotAction, SlotMessage>
public typealias FilamentStore = Store<FilamentState, FilamentAction, FilamentMessage>
public typealias SettingsStore = Store<SettingsState, SettingsAction, SettingsMessage>
public typealias BrowseStore = Store<BrowseState, BrowseAction, BrowseMessage>
public typealias ImportStore = Store<ImportState, ImportAction, ImportMessage>
