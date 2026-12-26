import BambuddyAPI
import Foundation
import ReflexKit

// A node shows the state and passes actions to `send`. It has no logic and it shows no secret.

extension AppModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        let route = switch state.route {
        case .starting: "starting"
        case .connection: "connection"
        case .main: "main"
        }
        return IntrospectionNode(
            name: "app",
            state: ["route": route],
            actions: [IntrospectionAction("start") { self.send(.start) }],
            lentActions: [
                IntrospectionAction("enterForeground") { self.send(.enterForeground) },
                IntrospectionAction("enterBackground") { self.send(.enterBackground) },
                IntrospectionAction("openShared", "text", String.self) { self.send(.openShared($0)) },
                IntrospectionAction("openWith", "path", String.self) {
                    self.send(.openFile(PickedFile(url: URL(fileURLWithPath: $0))))
                },
                IntrospectionAction("openLink", "id", Int.self) { self.send(.openPrinter($0)) },
            ],
            child: tour?.introspectionNode ?? connection?.introspectionNode ?? main?.introspectionNode,
        )
    }
}

extension TourModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(name: "tour", state: state, actions: [
            IntrospectionAction("next") { self.send(.next) },
            IntrospectionAction("back") { self.send(.back) },
            IntrospectionAction("togglePause") { self.send(.togglePause) },
            IntrospectionAction("close") { self.send(.close) },
            IntrospectionAction("startDemo") { self.send(.startDemo) },
        ])
    }
}

extension ConnectionModel: IntrospectionProviding {
    private struct Shown: Encodable {
        let step: ConnectionState.Step
        let address, username: String
        let method: ConnectionState.Method
        let tailnet: String?
        let hasPassword, hasKey, hasCode, isBusy, isExposed, sessionEnded, canContinue: Bool
        let hasPairingCode, hasNetwork, isChecking, isFormOpen: Bool
        let error: UserError?
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "connection",
            state: Shown(
                step: state.step, address: state.address, username: state.username, method: state.method,
                tailnet: tailnet.map { "\($0.state.status)" }, hasPassword: !state.password.isEmpty,
                hasKey: !state.key.isEmpty, hasCode: !state.code.isEmpty,
                isBusy: state.isBusy, isExposed: state.isExposed, sessionEnded: state.sessionEnded,
                canContinue: state.canContinue, hasPairingCode: state.offer != nil, hasNetwork: state.hasNetwork,
                isChecking: state.isChecking, isFormOpen: state.isFormOpen, error: state.error,
            ),
            actions: [
                IntrospectionAction("showForm", "isOpen", Bool.self) { self.send(.showForm($0)) },
                IntrospectionAction("setAddress", "text", String.self) { self.send(.setAddress($0)) },
                IntrospectionAction("setName", "text", String.self) { self.send(.setName($0)) },
                IntrospectionAction("connect") { self.send(.connect) },
                IntrospectionAction("selectMethod", "method", ConnectionState.Method.self) {
                    self.send(.selectMethod($0))
                },
                IntrospectionAction("setUsername", "text", String.self) { self.send(.setUsername($0)) },
                IntrospectionAction("setPassword", "text", String.self) { self.send(.setPassword($0)) },
                IntrospectionAction("setKey", "text", String.self) { self.send(.setKey($0)) },
                IntrospectionAction("signIn") { self.send(.signIn) },
                IntrospectionAction("setCode", "text", String.self) { self.send(.setCode($0)) },
                IntrospectionAction("verifyCode") { self.send(.verifyCode) },
                IntrospectionAction("back") { self.send(.back) },
                IntrospectionAction("startDemo") { self.send(.startDemo) },
                IntrospectionAction("setControl", "address", String.self) {
                    self.tailnet?.send(.setOwnControl(!$0.isEmpty))
                    self.tailnet?.send(.setControl($0))
                },
                IntrospectionAction("joinTailnet") { self.tailnet?.send(.join(host: self.state.host)) },
                IntrospectionAction("leaveTailnet") { self.tailnet?.send(.leave) },
            ],
        )
    }
}

extension MainModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        let child = if state.isSettingsOpen {
            settings.introspectionNode
        } else if slots.state.choice != nil {
            slots.introspectionNode
        } else {
            switch state.section {
            case .printers where setup.state.isOpen: setup.introspectionNode
            case .printers:
                virtualPrinters.state.opened == nil
                    ? printers.introspectionNode : virtualPrinters.introspectionNode
            case .queue where printProject.state.isOpen,
                 .history where printProject.state.isOpen: printProject.introspectionNode
            case .queue: queue.introspectionNode
            case .history:
                state.historyPage == .statistics ? statistics.introspectionNode : archive.introspectionNode
            case .filament: filament.introspectionNode
            case .models:
                if importer.state.isOpen {
                    importer.introspectionNode
                } else if upload.state.isOpen {
                    upload.introspectionNode
                } else if projectForm.state.draft != nil {
                    projectForm.introspectionNode
                } else if projectTransfer.isOpen {
                    projectTransfer.introspectionNode
                } else if state.modelsPage == .projects {
                    projects.introspectionNode
                } else if state.modelsPage == .library {
                    library.introspectionNode
                } else {
                    browse.introspectionNode
                }
            }
        }
        return IntrospectionNode(
            name: "main",
            state: state,
            lentActions: [
                IntrospectionAction("selectSection", "section", Section.self) { self.send(.selectSection($0)) },
                IntrospectionAction("selectHistoryPage", "page", HistoryPage.self) { self.send(.selectHistoryPage($0))
                },
                IntrospectionAction("selectModelsPage", "page", ModelsPage.self) { self.send(.selectModelsPage($0)) },
                IntrospectionAction("openVirtualPrinter", "id", Int.self) { self.virtualPrinters.send(.open($0)) },
                IntrospectionAction("addPrinter") { self.setup.send(.open) },
                IntrospectionAction("setAccountLock", "isOn", Bool.self) { self.setup.account.send(.setLock($0)) },
                IntrospectionAction("forgetAccount") { self.setup.account.send(.forget) },
                upload.selectAction,
                printProject.chooseAction(archive),
                printProject.chooseQueuedAction(queue),
                IntrospectionAction("openSettings") { self.send(.openSettings) },
                IntrospectionAction("closeSettings") { self.send(.closeSettings) },
                IntrospectionAction("ratingShown") { self.send(.ratingShown) },
                IntrospectionAction("addToList", "text", String.self) { self.stock.send(.addToList($0)) },
                IntrospectionAction("buy", "id", Int.self) { self.stock.send(.setBought($0, true)) },
                IntrospectionAction("keepOnList", "id", Int.self) { self.stock.send(.setBought($0, false)) },
                IntrospectionAction("removeItem", "id", Int.self) { self.stock.send(.removeItem($0)) },
                IntrospectionAction("dismissStockError") { self.stock.send(.dismissStockError) },
            ] + projectTransfer.lentActions(projects) + (slots.state.choice == nil ? slots.actions : []),
            child: child,
        )
    }
}

extension SettingsModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "settings", state: state, actions: [
                IntrospectionAction("signOut") { self.send(.signOut) },
                IntrospectionAction("confirmSignOut") { self.send(.confirmSignOut) },
                IntrospectionAction("cancelSignOut") { self.send(.cancelSignOut) },
                IntrospectionAction("setName", "text", String.self) { self.send(.setName($0)) },
                IntrospectionAction("setMessages", "isOn", Bool.self) { self.send(.setMessages($0)) },
                IntrospectionAction("setInstant", "isOn", Bool.self) { self.send(.setInstant($0)) },
                IntrospectionAction("openTour") { self.send(.openTour) },
                IntrospectionAction("setQuiet", "hours", QuietHours.self) { self.send(.setQuiet($0)) },
                IntrospectionAction("endQuiet") { self.send(.setQuiet(nil)) },
                IntrospectionAction("selectLanguage", "language", Language.self) { self.send(.selectLanguage($0)) },
            ],
        )
    }
}

extension PrinterListModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "printers",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("openPrinter", "id", Int.self) { self.send(.openPrinter($0)) },
                IntrospectionAction("showPrinter", "id", Int.self) { self.send(.showPrinter($0)) },
            ],
            lentActions: [IntrospectionAction("closePrinter") { self.send(.closePrinter) }],
            child: detail?.introspectionNode,
        )
    }
}

extension PrinterDetailModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "printer",
            state: state,
            actions: [
                IntrospectionAction("pause") { self.send(.pause) },
                IntrospectionAction("resume") { self.send(.resume) },
                IntrospectionAction("requestStop") { self.send(.requestStop) },
                IntrospectionAction("confirmStop") { self.send(.confirmStop) },
                IntrospectionAction("cancelStop") { self.send(.cancelStop) },
                IntrospectionAction("setLight", "isOn", Bool.self) { self.send(.setLight($0)) },
                IntrospectionAction("setSpeed", "speed", PrintSpeed.self) { self.send(.setSpeed($0)) },
                IntrospectionAction("clearPlate") { self.send(.clearPlate) },
                IntrospectionAction("clearProblems") { self.send(.clearProblems) },
                IntrospectionAction("answer", "reply", Reply.self) { self.send(.answer($0.code, $0.answer)) },
                IntrospectionAction("confirmAnswer") { self.send(.confirmAnswer) },
                IntrospectionAction("cancelAnswer") { self.send(.cancelAnswer) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ] + panels,
            child: care.state.isOpen ? care.introspectionNode : nil,
        )
    }

    private var panels: [IntrospectionAction] {
        [
            IntrospectionAction("openTasks") { self.care.send(.openTasks) },
            IntrospectionAction("refreshCare") { self.care.send(.refresh) },
            IntrospectionAction("setPower", "isOn", Bool.self) { self.care.send(.setPower($0)) },
            IntrospectionAction("confirmOff") { self.care.send(.confirmOff) },
            IntrospectionAction("cancelOff") { self.care.send(.cancelOff) },
            IntrospectionAction("setTemperature", "heat", Heat.self) { self.send(.setTemperature($0.heater, $0.target))
            },
            IntrospectionAction("setFan", "wind", Wind.self) { self.send(.setFan($0.fan, $0.speed)) },
            IntrospectionAction("openPanel", "panel", PrinterPanel.self) { self.send(.openPanel($0)) },
            IntrospectionAction("closePanel") { self.send(.closePanel) },
            IntrospectionAction("setDryingDelay", "hours", Int.self) { self.send(.setDryingDelay($0)) },
            IntrospectionAction("cancelPlanned", "id", Int.self) { self.send(.cancelPlanned($0)) },
            IntrospectionAction("load", "id", Int.self) { self.send(.load($0)) },
            IntrospectionAction("unload", "id", Int.self) { self.send(.unload($0)) },
            IntrospectionAction("setDrying", "drying", Dry.self) {
                self.send(.setDrying(temperature: $0.temperature, hours: $0.hours))
            },
            IntrospectionAction("startDrying") { self.send(.startDrying) },
            IntrospectionAction("stopDrying") { self.send(.stopDrying) },
            IntrospectionAction("toggleObject", "id", Int.self) { self.send(.toggleObject($0)) },
            IntrospectionAction("requestSkip") { self.send(.requestSkip) },
            IntrospectionAction("confirmSkip") { self.send(.confirmSkip) },
            IntrospectionAction("cancelSkip") { self.send(.cancelSkip) },
            IntrospectionAction("move", "move", PrinterMove.self) { self.send(.move($0)) },
            IntrospectionAction("setCheck", "check", Check.self) { self.send(.setCheck($0.check, $0.isOn)) },
            IntrospectionAction("setSensitivity", "sensitivity", CheckSensitivity.self) {
                self.send(.setSensitivity($0))
            },
        ]
    }

    private struct Reply: Decodable {
        let code: String
        let answer: ProblemAnswer
    }

    private struct Heat: Decodable {
        let heater: Heater
        let target: Int
    }

    private struct Wind: Decodable {
        let fan: Fan
        let speed: Int
    }

    private struct Dry: Decodable {
        let temperature, hours: Int
    }

    private struct Check: Decodable {
        let check: PrintCheck
        let isOn: Bool
    }
}

extension QueueModel: IntrospectionProviding {
    private struct Move: Decodable {
        let id, to: Int
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "queue",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("requestStart", "id", Int.self) { self.send(.requestStart($0)) },
                IntrospectionAction("confirmStart") { self.send(.confirmStart) },
                IntrospectionAction("cancelStart") { self.send(.cancelStart) },
                IntrospectionAction("move", "item", Move.self) { self.send(.move(id: $0.id, to: $0.to)) },
                IntrospectionAction("requestRemoval", "id", Int.self) { self.send(.requestRemoval($0)) },
                IntrospectionAction("confirmRemoval") { self.send(.confirmRemoval) },
                IntrospectionAction("cancelRemoval") { self.send(.cancelRemoval) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}

extension ArchiveModel: IntrospectionProviding {
    private struct Mark: Decodable {
        let id: Int
        let isFavorite: Bool
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "archive",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("loadMore") { self.send(.loadMore) },
                IntrospectionAction("search", "text", String.self) { self.send(.search($0)) },
                IntrospectionAction("removeCondition", "condition", SearchCondition.self) {
                    self.send(.removeCondition($0))
                },
                IntrospectionAction("setFavorite", "print", Mark.self) {
                    self.send(.setFavorite(id: $0.id, $0.isFavorite))
                },
                IntrospectionAction("openPrint", "id", Int.self) { self.send(.openPrint($0)) },
                IntrospectionAction("showPrint", "id", Int.self) { self.send(.showPrint($0)) },
                IntrospectionAction("closePrint") { self.send(.closePrint) },
                IntrospectionAction("requestPrintAgain") { self.send(.requestPrintAgain) },
                IntrospectionAction("selectPrinter", "id", Int.self) { self.send(.selectPrinter($0)) },
                IntrospectionAction("confirmPrintAgain") { self.send(.confirmPrintAgain) },
                IntrospectionAction("cancelPrintAgain") { self.send(.cancelPrintAgain) },
                IntrospectionAction("openTimelapse") { self.send(.openTimelapse) },
                IntrospectionAction("closeTimelapse") { self.send(.closeTimelapse) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}

extension VirtualPrinterModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "virtualPrinter",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("close") { self.send(.close) },
                IntrospectionAction("accept", "id", Int.self) { self.send(.accept($0)) },
                IntrospectionAction("requestDiscard", "id", Int.self) { self.send(.requestDiscard($0)) },
                IntrospectionAction("confirmDiscard") { self.send(.confirmDiscard) },
                IntrospectionAction("cancelDiscard") { self.send(.cancelDiscard) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}

extension LibraryModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "library",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("openFolder", "id", Int.self) { self.send(.openFolder($0)) },
                IntrospectionAction("closeFolder") { self.send(.closeFolder) },
                IntrospectionAction("search", "text", String.self) { self.send(.search($0)) },
                IntrospectionAction("showMore") { self.send(.showMore) },
                IntrospectionAction("openFile", "id", Int.self) { self.send(.openFile($0)) },
                IntrospectionAction("closeFile") { self.send(.closeFile) },
                IntrospectionAction("slice") { self.send(.slice) },
                IntrospectionAction("requestQueue") { self.send(.requestQueue) },
                IntrospectionAction("selectPrinter", "id", Int.self) { self.send(.selectPrinter($0)) },
                IntrospectionAction("confirmQueue") { self.send(.confirmQueue) },
                IntrospectionAction("cancelQueue") { self.send(.cancelQueue) },
                IntrospectionAction("requestRemoval") { self.send(.requestRemoval) },
                IntrospectionAction("confirmRemoval") { self.send(.confirmRemoval) },
                IntrospectionAction("cancelRemoval") { self.send(.cancelRemoval) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
            ],
        )
    }
}

extension FilamentModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "filament",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("showLowOnly", "isOn", Bool.self) { self.send(.showLowOnly($0)) },
                IntrospectionAction("search", "text", String.self) { self.send(.search($0)) },
                IntrospectionAction("addSpool") { self.send(.addSpool) },
                IntrospectionAction("openSpool", "id", Int.self) { self.send(.openSpool($0)) },
                IntrospectionAction("edit", "draft", SpoolDraft.self) { self.send(.edit($0)) },
                IntrospectionAction("save") { self.send(.save) },
                IntrospectionAction("requestArchive") { self.send(.requestArchive) },
                IntrospectionAction("confirmArchive") { self.send(.confirmArchive) },
                IntrospectionAction("cancelArchive") { self.send(.cancelArchive) },
                IntrospectionAction("closeSpool") { self.send(.closeSpool) },
                IntrospectionAction("discardChanges") { self.send(.discardChanges) },
                IntrospectionAction("keepChanges") { self.send(.keepChanges) },
            ],
        )
    }
}

extension StatisticsModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "statistics",
            state: state,
            actions: [
                IntrospectionAction("refresh") { self.send(.refresh) },
                IntrospectionAction("selectPeriod", "period", StatisticsPeriod.self) { self.send(.selectPeriod($0)) },
                IntrospectionAction("selectBar", "id", Int.self) { self.send(.selectBar($0)) },
            ],
        )
    }
}

extension PrinterCareModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "care",
            state: state,
            actions: [
                IntrospectionAction("closeTasks") { self.send(.closeTasks) },
                IntrospectionAction("requestDone", "id", Int.self) { self.send(.requestDone($0)) },
                IntrospectionAction("confirmDone") { self.send(.confirmDone) },
                IntrospectionAction("cancelDone") { self.send(.cancelDone) },
                IntrospectionAction("dismissCareError") { self.send(.dismissError) },
            ],
        )
    }
}

extension BrowseModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "makerWorld",
            state: state,
            actions: [
                IntrospectionAction("pageChanged", "address", String.self) { self.send(.pageChanged($0)) },
                IntrospectionAction("loadStarted") { self.send(.loadStarted) },
                IntrospectionAction("loadEnded") { self.send(.loadEnded) },
                IntrospectionAction("loadFailed") { self.send(.loadFailed) },
                IntrospectionAction("downloadCancelled") { self.send(.downloadCancelled) },
                IntrospectionAction("openOutside", "address", String.self) { self.send(.openOutside($0)) },
                IntrospectionAction("historyChanged", "canGoBack", Bool.self) {
                    self.send(.historyChanged(canGoBack: $0))
                },
                IntrospectionAction("goBack") { self.send(.goBack) },
                IntrospectionAction("reload") { self.send(.reload) },
                IntrospectionAction("goHome") { self.send(.goHome) },
                IntrospectionAction("save") { self.send(.save) },
                IntrospectionAction("enterLink") { self.send(.enterLink) },
                IntrospectionAction("openInBrowser") { self.send(.openInBrowser) },
                IntrospectionAction("dismissNote") { self.send(.dismissNote) },
            ],
        )
    }
}

extension ImportModel: IntrospectionProviding {
    private struct Choice: Decodable {
        let kind: ImportState.PresetKind
        let id: String
    }

    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "import",
            state: state,
            actions: [
                IntrospectionAction("setLink", "text", String.self) { self.send(.setLink($0)) },
                IntrospectionAction("resolve") { self.send(.resolve) },
                IntrospectionAction("selectPlate", "id", Int.self) { self.send(.selectPlate($0)) },
                IntrospectionAction("save") { self.send(.save) },
                IntrospectionAction("openInBrowser") { self.send(.openInBrowser) },
                IntrospectionAction("dismissError") { self.send(.dismissError) },
                IntrospectionAction("loadRecent") { self.send(.loadRecent) },
                IntrospectionAction("close") { self.send(.close) },
                IntrospectionAction("setEmail", "text", String.self) { self.send(.setEmail($0)) },
                IntrospectionAction("setPassword", "text", String.self) { self.send(.setPassword($0)) },
                IntrospectionAction("setCode", "text", String.self) { self.send(.setCode($0)) },
                IntrospectionAction("signIn") { self.send(.signIn) },
                IntrospectionAction("cancelSignIn") { self.send(.cancelSignIn) },
                IntrospectionAction("slice") { self.send(.slice) },
                IntrospectionAction("selectPreset", "preset", Choice.self) {
                    self.send(.selectPreset($0.kind, $0.id))
                },
                IntrospectionAction("setFileSettings", "isOn", Bool.self) { self.send(.setFileSettings($0)) },
                IntrospectionAction("confirmSlice") { self.send(.confirmSlice) },
                IntrospectionAction("cancelSlice") { self.send(.cancelSlice) },
                IntrospectionAction("addToQueue") { self.send(.addToQueue) },
                IntrospectionAction("openInStudio") { self.send(.openInStudio) },
            ],
        )
    }
}
