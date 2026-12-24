import BambuddyAPI
import BambuddyDemo
import Foundation
import ReflexKit

public enum BrowseAction: Sendable {
    /// The web view reports the address of its main page. This is all that the app reads.
    case pageChanged(String)
    case loadStarted
    case loadEnded
    case loadFailed
    /// The web view cancelled a download: the server makes the downloads.
    case downloadCancelled
    /// The person selected a link to a different site.
    case openOutside(String)
    case historyChanged(canGoBack: Bool)
    case goBack
    case reload
    case goHome
    case save
    case enterLink
    case openInBrowser
    case dismissNote
}

public enum BrowseMessage: Sendable {
    case setVisible(Bool)
}

public struct BrowseState: Codable, Equatable, Sendable {
    /// A command for the web view. A new number makes the view do it one time.
    public struct Command: Codable, Equatable, Sendable {
        public enum Kind: String, Codable, Sendable {
            case back, reload, home
        }

        public var kind: Kind
        public var number: Int
    }

    public static let home = "https://makerworld.com/"

    public var isDemo: Bool
    /// The section was open one time. Before that, the app makes no web view.
    public var hasOpened = false
    public var isVisible = false
    public var address: String?
    /// The model of the page. nil hides the button.
    public var link: ModelLink?
    public var isLoading = false
    public var hasFailed = false
    public var canGoBack = false
    public var hasCancelledDownload = false
    public var command: Command?
}

/// The site in the web view. The model knows only the address of the page.
public final class BrowseModel: ScreenModel<BrowseState, BrowseAction, BrowseMessage> {
    /// The section opens the card of a model, or the link field when there is no model.
    var onImport: (@MainActor (ModelLink?) -> Void)?

    private let open: OpenURL

    init(isDemo: Bool, open: @escaping OpenURL) {
        self.open = open
        var state = BrowseState(isDemo: isDemo)
        if isDemo {
            // The demo shows an example and does not load the site.
            state.link = DemoMaker.example
        }
        super.init(initialState: state)
    }

    override public func update(_ state: inout BrowseState, _ event: Event) -> Effect<BrowseMessage> {
        switch event {
        case let .action(.pageChanged(address)):
            state.address = address
            state.link = ModelLink(page: address)
            state.hasCancelledDownload = false
        case .action(.loadStarted):
            state.isLoading = true
            state.hasFailed = false
        case .action(.loadEnded): state.isLoading = false
        case .action(.loadFailed):
            state.isLoading = false
            state.hasFailed = true
        case .action(.downloadCancelled): state.hasCancelledDownload = true
        case let .action(.openOutside(address)):
            guard PageRule(address, isMainPage: true) == .openOutside, let url = URL(string: address) else {
                return .none
            }
            return .run { [open] _ in open(url) }
        case let .action(.historyChanged(canGoBack)): state.canGoBack = canGoBack
        case .action(.goBack): command(&state, .back)
        case .action(.reload): command(&state, .reload)
        case .action(.goHome): command(&state, .home)
        case .action(.save):
            guard let link = state.link else { return .none }
            state.hasCancelledDownload = false
            return .run { [weak self] _ in self?.onImport?(link) }
        case .action(.enterLink):
            return .run { [weak self] _ in self?.onImport?(nil) }
        case .action(.openInBrowser):
            guard !state.isDemo, let url = URL(string: state.address ?? BrowseState.home) else { return .none }
            return .run { [open] _ in open(url) }
        case .action(.dismissNote): state.hasCancelledDownload = false
        case let .message(.setVisible(isVisible)):
            state.isVisible = isVisible
            state.hasOpened = state.hasOpened || isVisible
        }
        return .none
    }

    private func command(_ state: inout BrowseState, _ kind: BrowseState.Command.Kind) {
        state.hasFailed = false
        state.command = BrowseState.Command(kind: kind, number: (state.command?.number ?? 0) + 1)
    }
}

/// The decision about a page that the web view wants to load.
public enum PageRule: Equatable, Sendable {
    case load
    /// The browser of the system opens the page.
    case openOutside
    case refuse

    /// The words in the path of the Bambu Lab sign-in. The other pages of Bambu Lab open in the browser.
    private static let signIn = ["sign", "login", "logout", "account", "oauth", "sso", "callback", "ticket"]

    public init(_ address: String, isMainPage: Bool) {
        guard let parts = URLComponents(string: address), let scheme = parts.scheme?.lowercased() else {
            self = .refuse
            return
        }
        guard isMainPage else {
            // The parts of a page, for example a video. They cannot start a different app.
            self = ["https", "about", "blob", "data"].contains(scheme) ? .load : .refuse
            return
        }
        guard scheme == "https" || scheme == "http", let host = parts.host?.lowercased() else {
            self = address == "about:blank" ? .load : .refuse
            return
        }
        func belongs(to domain: String) -> Bool {
            host == domain || host.hasSuffix("." + domain)
        }
        let path = parts.path.lowercased()
        let isSignIn = belongs(to: "bambulab.com") && Self.signIn.contains { path.contains($0) }
        self = scheme == "https" && (belongs(to: ModelLink.host) || isSignIn) ? .load : .openOutside
    }
}
