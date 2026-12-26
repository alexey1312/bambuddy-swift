import BambuddyAPI
import Foundation

public enum PrinterSetupAction: Sendable {
    case open, close
    /// Reads the rights again after an error.
    case retry
    case setSubnet(String)
    case search, stopSearch
    case select(FoundPrinter.ID)
    case enterByHand
    case setName(String), setAddress(String), setSerial(String), setCode(String)
    /// Shows the fields that the search filled.
    case editDetails
    case submit
    /// Ends the check. The creation of the printer has no stop.
    case stopCheck
    case back
    case openServerPage
    /// Closes the screen and shows the new printer.
    case finish
}

public enum PrinterSetupMessage: Sendable {
    case rights(Result<AccountRights, APIError>)
    case account(AccountEvent)
    case place(Result<SearchPlace, APIError>)
    case progress(SearchProgress)
    case found([FoundPrinter])
    case searchEnded(APIError?)
    /// The seconds since the start of the search or the check.
    case second(Int)
    /// The check is good, and the server creates the printer now.
    case creating
    case result(PrinterSetupResult)
    case setActive(Bool)
    case forgetCode
}

/// What the account next to the API key can do for this screen.
public enum AccountEvent: Sendable {
    case ready(BambuddyClient, AccountRights)
    case signIn, noRight, stopped
    case failed(APIError)
}

public enum PrinterSetupResult: Sendable {
    case added(id: Int?, warnings: [PrinterCheck.Warning])
    case problem(PrinterSetupProblem)
    /// The server already has a printer with this serial number.
    case known(id: Int)
    case failed(APIError)
}

public enum PrinterSetupProblem: String, Codable, Sendable {
    /// The text is not an address in a network.
    case address
    case noAnswer, wrongCode, unclear, sameSerial
    /// The server does not accept a value of the form.
    case refused
    /// The connection ended, and the app cannot find out if the server has the printer.
    case uncertain

    /// The form shows a problem of one field. Each other problem has its own page.
    var hasPage: Bool {
        switch self {
        case .address, .wrongCode, .refused: false
        case .noAnswer, .unclear, .sameSerial, .uncertain: true
        }
    }
}

public struct PrinterSetupState: Equatable, Sendable {
    public enum Step: String, Codable, Sendable {
        case closed, preparing, signIn, noRight, search, form, added
    }

    /// What the person sees.
    public enum Page: String, Codable, Sendable {
        case closed, preparing, signIn, noRight, search, nothing, form, checking, problem, added
    }

    public var step = Step.closed
    /// The address of the server is public and has no encryption.
    public var isExposed: Bool
    public var error: UserError?

    public var canSearch = false
    public var isContainer = false
    public var subnet = ""
    public var isSubnetWrong = false
    public var isSearching = false
    /// A search came to its end.
    public var hasSearched = false
    public var progress: SearchProgress?
    /// The seconds of the search or of the check.
    public var seconds = 0
    public var found: [FoundPrinter] = []

    public var name = ""
    public var address = ""
    public var serial = ""
    public var code = Secret()
    public var model: String?
    /// The search did not fill all fields, or the person wants to change them.
    public var showsDetails = true
    public var isBusy = false
    /// The check is complete, and the server creates the printer.
    public var isCreating = false
    public var problem: PrinterSetupProblem?

    public var warnings: [PrinterCheck.Warning] = []
    public var added: Int?
    var leftAt: Date?
    /// The form comes back after a new sign-in.
    var returnsToForm = false
    /// The server can have the printer with this number after a lost answer.
    var uncertainSerial: String?
    /// The value of `uncertainSerial` before the current check.
    var lostSerial: String?

    public init(isExposed: Bool) {
        self.isExposed = isExposed
    }

    public var page: Page {
        switch step {
        case .closed: .closed
        case .preparing: .preparing
        case .signIn: .signIn
        case .noRight: .noRight
        case .search: hasSearched && !isSearching && found.isEmpty ? .nothing : .search
        case .form: isBusy ? .checking : problem?.hasPage == true ? .problem : .form
        case .added: .added
        }
    }

    public var canGoBack: Bool {
        page == .problem || page == .form && canSearch
    }

    public var isOpen: Bool {
        step != .closed
    }

    public var canSubmit: Bool {
        step == .form && !isBusy && ![name, address, serial, code.value].contains { $0.trimmed.isEmpty }
    }
}

extension String {
    var trimmed: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
