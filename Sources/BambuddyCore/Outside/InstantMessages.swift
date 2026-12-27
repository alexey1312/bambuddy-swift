import BambuddyAPI
import Foundation

/// The connection between Bambuddy, the push service and this phone.
public struct PushRegistration: Codable, Equatable, Sendable {
    public var keys: PushKeys
    /// The number of the webhook on the Bambuddy server.
    public var webhook: Int
    /// The address of that server.
    public var server: String

    public init(keys: PushKeys, webhook: Int, server: String) {
        self.server = server
        self.keys = keys
        self.webhook = webhook
    }
}

/// Switches the messages without a delay on and off.
///
/// Bambuddy sends an event to the push service, and the service sends it to Apple.
public struct InstantMessages: Sendable {
    private let services: AppServices

    /// nil when this platform has no push service.
    public init?(_ services: AppServices) {
        guard services.push != nil, services.notifier != nil else { return nil }
        self.services = services
    }

    /// Adds the phone to the service, and the service to Bambuddy.
    func enable(_ client: BambuddyClient, sendsTest: Bool = true) async throws {
        guard let push = services.push, let profile = try await profile(client.printers()) else {
            throw APIError.unreachable
        }
        let keys = try await push.add(profile)
        do {
            let webhook = try await client.addWebhook(name: "Layerbay", url: push.webhook(keys))
            do {
                // The user sees a message now, so they know that it works.
                if sendsTest {
                    try await client.testWebhook(webhook)
                }
            } catch {
                try? await client.removeWebhook(webhook)
                throw error
            }
            services.preferences.savePush(PushRegistration(
                keys: keys, webhook: webhook, server: client.address.text,
            ))
        } catch {
            // Without the webhook, the phone has no use on the service.
            try? await push.remove(keys)
            throw error
        }
    }

    /// Removes both parts. An error changes nothing for the user: the messages are off on this phone.
    func disable(_ client: BambuddyClient?) async {
        guard let registration = services.preferences.loadPush() else { return }
        services.preferences.savePush(nil)
        await end(registration, client)
    }

    /// The registration of a server that is not open any more. The caller ends it.
    func release(unless address: ServerAddress) -> PushRegistration? {
        guard let registration = services.preferences.loadPush(),
              registration.server != address.text else { return nil }
        services.preferences.savePush(nil)
        return registration
    }

    /// The service forgets the phone first: this also works without the old server.
    func end(_ registration: PushRegistration, _ client: BambuddyClient?) async {
        try? await services.push?.remove(registration.keys)
        try? await client?.removeWebhook(registration.webhook)
    }

    /// Gives the current tokens, the language and the printers to the service.
    public func update(_ printers: [Printer], startToken: String?) async {
        guard let registration = services.preferences.loadPush(), let session = services.store.load() else { return }
        guard registration.server == session.address.text else {
            // The user connected to a different server. The old one is out of reach.
            await disable(nil)
            return
        }
        guard let push = services.push, var profile = await profile(printers)
        else { return }
        profile.startToken = startToken
        do {
            try await push.update(profile, registration.keys)
            try? await services.client(for: session).permitHelper(webhook: registration.webhook)
        } catch APIError.unauthorized {
            // The service forgot this phone after a long time. Start again.
            guard session.credential != nil else { return }
            let client = services.client(for: session)
            await disable(client)
            try? await enable(client)
        } catch {
            // The next start of the app tries again.
        }
    }

    public func setActivity(printer: String, token: String?, progress: Int) async {
        guard let registration = services.preferences.loadPush() else { return }
        try? await services.push?.setActivity(
            printer: printer, token: token, progress: progress, registration.keys,
        )
    }

    private func profile(_ printers: [Printer]) async -> PushProfile? {
        guard let notifier = services.notifier, let token = await notifier.deviceToken() else { return nil }
        return PushProfile(
            token: token, isSandbox: notifier.isSandbox, language: services.preferences.loadLanguage().code,
            printers: printers.map { .init(id: $0.id, name: $0.name) },
            quiet: services.preferences.loadQuiet().map {
                .init(start: $0.start, end: $0.end, zone: TimeZone.current.identifier)
            },
        )
    }
}

public extension Language {
    /// The language of the texts. `system` becomes the first language of the device that the app has.
    var code: String {
        guard self == .system else { return rawValue }
        let known = Language.allCases.map(\.rawValue)
        return Locale.preferredLanguages.lazy.map { String($0.prefix(2)) }.first { known.contains($0) } ?? "en"
    }
}
