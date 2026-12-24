import Foundation

/// A model on makerworld.com, and one print profile of it when the link names one.
public struct ModelLink: Codable, Equatable, Hashable, Sendable {
    public enum Failure: Error, Codable, Equatable, Sendable {
        case notAModel
        /// makerworld.com.cn: the Bambuddy server does not accept this site.
        case chineseSite
    }

    public static let host = "makerworld.com"

    public var model: Int
    public var profile: Int?

    public init(model: Int, profile: Int? = nil) {
        self.model = model
        self.profile = profile
    }

    /// The address of a page in the web view.
    public init?(page: String) {
        guard case let .success(link) = Self.parse(page), page.lowercased().hasPrefix("https://") else { return nil }
        self = link
    }

    /// The first model link in a text. A share sheet can add the name of the model before the link.
    public static func find(in text: String) -> Result<ModelLink, Failure> {
        var failure = Failure.notAModel
        for word in text.split(whereSeparator: { $0.isWhitespace || "<>\"'()[]«»".contains($0) }) {
            var word = String(word)
            // A word before the link can end with a colon: "Look:https://…".
            if let start = word.range(of: "https://", options: .caseInsensitive) {
                word = String(word[start.lowerBound...])
            }
            while let last = word.last, ".,;:!?".contains(last) {
                word.removeLast()
            }
            switch parse(word) {
            case let .success(link): return .success(link)
            case .failure(.chineseSite): failure = .chineseSite
            case .failure(.notAModel): break
            }
        }
        return .failure(failure)
    }

    /// Without a language in the path: the site selects it for the person.
    public var url: URL? {
        URL(string: "https://\(Self.host)/models/\(model)" + (profile.map { "#profileId-\($0)" } ?? ""))
    }

    static func isHost(_ host: String, of domain: String) -> Bool {
        let host = host.lowercased()
        return host == domain || host.hasSuffix("." + domain)
    }

    private static func parse(_ text: String) -> Result<ModelLink, Failure> {
        let address = text.contains("://") ? text : "https://" + text
        guard let parts = URLComponents(string: address), parts.scheme?.lowercased() == "https",
              parts.user == nil, parts.password == nil, parts.port == nil, let host = parts.host
        else { return .failure(.notAModel) }
        if isHost(host, of: "makerworld.com.cn") {
            return .failure(.chineseSite)
        }
        let path = parts.path.split(separator: "/")
        guard isHost(host, of: Self.host), let place = path.firstIndex(of: "models"), place + 1 < path.count,
              let model = number(at: path[place + 1])
        else { return .failure(.notAModel) }
        let profile = parts.fragment.flatMap { fragment in
            fragment.range(of: "profileId-").flatMap { number(at: fragment[$0.upperBound...]) }
        }
        return .success(ModelLink(model: model, profile: profile))
    }

    /// The number at the start of "123-name". A name that starts with a digit is not a number.
    private static func number(at text: Substring) -> Int? {
        let digits = text.prefix { $0.isASCII && $0.isNumber }
        let rest = text.dropFirst(digits.count).first
        guard rest == nil || rest == "-" || rest == "&" || rest == "?", let number = Int(digits), number > 0 else {
            return nil
        }
        return number
    }
}
