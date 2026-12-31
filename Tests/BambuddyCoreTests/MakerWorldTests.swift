import BambuddyAPI
import BambuddyCore
import BambuddyDemo
import Foundation
import ReflexKit
import Testing

extension BehaviorTests {
    @MainActor
    @Suite("MakerWorld")
    struct MakerWorldTests {
        private static let link = "https://makerworld.com/en/models/10001-planter"

        private func open() async -> Driver {
            let app = await Driver()
            app.openSite()
            return app
        }

        /// Opens the card of the example.
        private func card(_ link: String = Self.link) async -> Driver {
            let app = await open()
            app.perform("enterLink")
            await app.until("the link field is open") { app.screen == "import" }
            app.perform("setLink", text: link)
            app.perform("resolve")
            await app.until("the card is open") { app.state["step"] == .string("card") }
            return app
        }

        private func saved() async -> Driver {
            let app = await card()
            app.perform("save")
            await app.until("the file is saved") {
                app.state["step"] == .string("saved") && app.state["hasSlicer"] != nil
            }
            return app
        }

        private func page(_ app: Driver, _ address: String) {
            app.perform("pageChanged", .object(["address": .string(address)]))
        }

        private func kind(_ app: Driver) -> String? {
            app.state["error"]?["kind"]?.stringValue
        }

        // MARK: The site in the app

        @Test("The button belongs to the model of the page, also without a page load")
        func page() async {
            let app = await open()
            #expect(app.state["link"] == nil)
            page(app, "https://makerworld.com/en/models/10001-planter")
            #expect(app.state["link"]?["model"] == .number(10001))
            page(app, "https://makerworld.com/en/models/10002-lamp")
            #expect(app.state["link"]?["model"] == .number(10002))
            page(app, "https://makerworld.com/en/collections")
            #expect(app.state["link"] == nil)
        }

        @Test("The button opens the card with the profile of the page")
        func profile() async {
            let app = await open()
            page(app, "https://makerworld.com/en/models/10001-planter#profileId-456")
            app.perform("save")
            await app.until("the card is open") { app.state["step"] == .string("card") }
            #expect(app.state["plate"] == .number(456))
        }

        @Test("Before the section opens, the app does not load the site")
        func closed() async {
            let app = await Driver()
            #expect(app.app.main?.browse.state.hasOpened == false)
            app.openSite()
            #expect(app.app.main?.browse.state.hasOpened == true)
        }

        @Test("A cancelled download offers the import, and an error of the site offers a new try")
        func notes() async {
            let app = await open()
            page(app, Self.link)
            app.perform("downloadCancelled")
            #expect(app.state["hasCancelledDownload"] == .bool(true))
            app.perform("loadFailed")
            #expect(app.state["hasFailed"] == .bool(true))
            app.perform("reload")
            #expect(app.state["hasFailed"] == .bool(false))
            #expect(app.state["command"]?["kind"] == .string("reload"))
        }

        @Test("A link to a different site opens in the browser")
        func outsideLink() async {
            let app = await open()
            app.perform("openOutside", .object(["address": .string("https://example.com/")]))
            app.perform("openOutside", .object(["address": .string("bambustudioopen://x")]))
            await app.until("the browser is open") { !app.opened.urls.isEmpty }
            #expect(app.opened.urls.map(\.absoluteString) == ["https://example.com/"])
        }

        @Test("The rules for the pages of the web view", arguments: [
            ("https://makerworld.com/en", true, PageRule.load),
            ("https://bambulab.com/en/sign-in", true, .load),
            ("https://bambulab.com/en/store", true, .openOutside),
            ("https://accounts.google.com/o/oauth2", true, .openOutside),
            ("https://example.com/", true, .openOutside),
            ("http://makerworld.com/", true, .openOutside),
            ("bambustudioopen://x", true, .refuse),
            ("javascript:alert(1)", true, .refuse),
            ("https://player.example.com/video", false, .load),
            ("intent://x", false, .refuse),
        ])
        func rules(address: String, isMainPage: Bool, rule: PageRule) {
            #expect(PageRule(address, isMainPage: isMainPage) == rule)
        }

        // MARK: Link

        @Test("A shared text with a link opens the card")
        func shared() async {
            let app = await Driver()
            app.perform("openShared", text: "Look at this: \(Self.link)")
            await app.until("the card is open") {
                app.screen == "import" && app.state["step"] == .string("card")
            }
            #expect(app.state(of: "main")["section"] == .string("models"))
        }

        @Test("A text that comes before the connection waits for it")
        func sharedEarly() async {
            let app = await Driver(signedIn: false, forbidsNetwork: true)
            app.perform("openShared", text: Self.link)
            #expect(app.screen == "connection")
            app.perform("startDemo")
            await app.until("the card is open") { app.screen == "import" && app.state["step"] == .string("card") }
        }

        @Test("An incorrect link sends no request", arguments: [
            ("https://makerworld.com.cn/zh/models/1", "chineseSite"), ("https://example.com/models/1", "notAModel"),
        ])
        func incorrectLink(link: String, error: String) async {
            let app = await open()
            app.perform("enterLink")
            await app.until("the link field is open") { app.screen == "import" }
            app.perform("setLink", text: link)
            app.perform("resolve")
            #expect(kind(app) == error)
            #expect(await app.requests("makerworld/resolve").isEmpty)
        }

        // MARK: Card and import

        @Test("The first import, then the same import again")
        func importTwice() async {
            let app = await saved()
            #expect(app.state["file"]?["was_existing"] == .bool(false))
            #expect(await app.requests("makerworld/import").count == 1)
            app.perform("close")
            await app.until("the import is in the list") {
                app.app.main?.importer.state.recent.map(\.name) == ["Ribbed planter"]
            }
            app.perform("openShared", text: Self.link)
            await app.until("the card is open") { app.state["step"] == .string("card") }
            #expect(app.state["card"]?["libraryFiles"]?.arrayValue?.count == 1)
            app.perform("save")
            await app.until("the file is saved") { app.state["step"] == .string("saved") }
            #expect(app.state["file"]?["was_existing"] == .bool(true))
        }

        @Test("Each error has its own kind and causes no second request")
        func errors() async {
            let app = await card("https://makerworld.com/models/10003")
            app.perform("save")
            await app.until("the paid model is refused") { kind(app) == "modelRefused" }
            #expect(app.state["error"]?["reason"] == .string("This model needs points"))
            await app.server.setCaptcha(true)
            app.perform("save")
            await app.until("MakerWorld does not answer") { kind(app) == "makerWorld" }
            await app.clock.advance(60)
            #expect(await app.requests("makerworld/import").count == 2)
            app.perform("close")
            await app.until("the section is visible") { app.screen == "makerWorld" }
            app.perform("enterLink")
            await app.until("the link field is open") { app.screen == "import" }
            app.perform("setLink", text: "https://makerworld.com/models/99")
            app.perform("resolve")
            await app.until("the model does not exist") { kind(app) == "noModel" }
        }

        // MARK: Bambu Cloud

        @Test("Without a Bambu Cloud sign-in the card stays, and a code by email completes the sign-in")
        func emailCode() async {
            let app = await Driver()
            await app.server.setCloud(.signedOut)
            app.perform("openShared", text: Self.link)
            await app.until("the card is open") { app.state["step"] == .string("card") }
            app.perform("save")
            #expect(app.state["signIn"]?["reason"] == .string("missing"))
            #expect(await app.requests("makerworld/import").isEmpty)
            app.perform("setEmail", text: "maker@example.com")
            app.perform("setPassword", text: "wrong")
            app.perform("signIn")
            await app.until("the password is refused") {
                app.state["signIn"]?["error"]?["kind"] == .string("cloudRefused")
            }
            app.perform("setPassword", text: DemoMaker.password)
            app.perform("signIn")
            await app.until("the server waits for the code") { app.state["signIn"]?["method"] == .string("email") }
            app.perform("setCode", text: DemoMaker.code)
            app.perform("signIn")
            await app.until("the sign-in is complete") { app.state["signIn"] == nil }
            #expect(app.state["step"] == .string("card"))
            app.perform("save")
            await app.until("the file is saved") { app.state["step"] == .string("saved") }
        }

        @Test("The introspection shows no password, no code and no ticket")
        func secrets() async throws {
            let app = await Driver()
            await app.server.setCloud(.signedOut)
            app.perform("openShared", text: Self.link)
            await app.until("the card is open") { app.state["step"] == .string("card") }
            app.perform("save")
            app.perform("setEmail", text: "app@example.com")
            app.perform("setPassword", text: DemoMaker.password)
            #expect(try !String(decoding: JSONEncoder().encode(app.state), as: UTF8.self).contains(DemoMaker.password))
            app.perform("signIn")
            await app.until("the server waits for the code") {
                app.state["signIn"]?["method"] == .string("authenticator")
            }
            app.perform("setCode", text: DemoMaker.code)
            let text = try String(decoding: JSONEncoder().encode(app.state), as: UTF8.self)
            #expect(!text.contains(DemoMaker.code) && !text.contains("ticket"))
            #expect(app.app.main?.importer.state.signIn?.password.isEmpty == true)
            app.perform("signIn")
            await app.until("the sign-in is complete") { app.state["signIn"] == nil }
        }

        @Test("An expired sign-in keeps the session with Bambuddy")
        func expired() async {
            let app = await card()
            await app.server.setCloud(.expired)
            app.perform("save")
            await app.until("the app asks for the sign-in") { app.state["signIn"]?["reason"] == .string("expired") }
            #expect(app.state["step"] == .string("card"))
            await app.server.setCaptcha(true)
            app.perform("setEmail", text: "maker@example.com")
            app.perform("setPassword", text: DemoMaker.password)
            app.perform("signIn")
            await app.until("Bambu asks for a CAPTCHA") {
                app.state["signIn"]?["error"]?["kind"] == .string("captcha")
            }
        }

        // MARK: From the file to the print

        @Test("The slicer makes a file, and this file goes to the queue")
        func slice() async throws {
            let app = await saved()
            app.perform("addToQueue")
            #expect(app.screen == "import")
            app.perform("slice")
            await app.until("the presets are loaded") { app.app.main?.importer.state.slice?.canSlice == true }
            // The demo has an A1, and the profile is for it.
            #expect(app.state["slice"]?["printer"]?["name"] == .string("Bambu Lab X1 Carbon 0.4 nozzle"))
            #expect(app.state["slice"]?["process"]?["name"] == .string("0.20mm Standard @BBL X1C"))
            app.perform("selectPreset", .object(["preset": .object([
                "kind": .string("printer"), "id": .string("Bambu Lab A1 0.4 nozzle"),
            ])]))
            #expect(app.state["slice"]?["process"]?["name"] == .string("0.20mm Standard @BBL A1"))
            app.perform("confirmSlice")
            await app.until("the job runs") { app.state["job"]?["status"] == .string("waiting") }
            let body = try #require(await app.requests("library/files/300/slice").first?.body)
            let order = try JSONDecoder().decode(JSONValue.self, from: body)
            #expect(order["printer_preset"]?["id"] == .string("Bambu Lab A1 0.4 nozzle"))
            #expect(order["export_3mf"] == .bool(true))
            for _ in 0 ..< 4 {
                await app.clock.advance(2)
            }
            await app.until("the file is sliced") { app.state["sliced"] != nil }
            app.perform("addToQueue")
            await app.until("the start screen is ready") {
                app.screen == "printStart" && app.state["isLoading"] == .bool(false)
            }
            // The A1 that the file is for.
            #expect(app.state["printer"] == .number(2))
            app.perform("confirm")
            await app.until("the file is in the queue") { app.state["isInQueue"] == .bool(true) }
            #expect(await app.requests("queue/").count { $0.method == "POST" } == 1)
        }

        @Test("A failed slice job shows its reason, and the file stays")
        func sliceFailure() async {
            let app = await saved()
            await app.server.setSlicer(true, failure: "The model is too large")
            app.perform("slice")
            await app.until("the presets are loaded") { app.app.main?.importer.state.slice?.canSlice == true }
            app.perform("confirmSlice")
            await app.until("the job runs") { app.state["job"] != nil }
            for _ in 0 ..< 4 {
                await app.clock.advance(2)
            }
            await app.until("the reason is visible") { kind(app) == "slicing" }
            #expect(app.state["error"]?["reason"] == .string("The model is too large"))
            #expect(app.state["file"] != nil)
        }

        /// Starts the slice of the imported file and waits until its job runs.
        private func slicing() async -> Driver {
            let app = await saved()
            app.perform("slice")
            await app.until("the presets are loaded") { app.app.main?.importer.state.slice?.canSlice == true }
            app.perform("confirmSlice")
            await app.until("the job runs") { app.state["job"] != nil }
            return app
        }

        private func finish(_ app: Driver) async {
            for _ in 0 ..< 4 {
                await app.clock.advance(2)
            }
        }

        @Test("After the slice, the card has the time and the weight and opens the library")
        func result() async {
            let app = await slicing()
            await finish(app)
            await app.until("the file is sliced") { app.state["sliced"] != nil }
            #expect(app.app.main?.importer.state.seconds ?? 0 > 0)
            #expect(app.app.main?.importer.state.grams ?? 0 > 0)
            let sliced = app.app.main?.importer.state.sliced?.id
            app.perform("showInLibrary")
            await app.until("the library shows the file") {
                app.screen == "library" && app.app.main?.library.state.opened == sliced
            }
            #expect(app.app.main?.state.slices.isEmpty == true)
        }

        @Test("The result of a slice comes also after its card closed")
        func resultWithoutCard() async throws {
            let app = await slicing()
            let source = try #require(app.app.main?.importer.state.file?.id)
            app.perform("close")
            await finish(app)
            await app.until("the app tells the result") { app.app.main?.state.slices.count == 1 }
            let result = try #require(app.app.main?.state.slices.first)
            #expect(result.id == source && result.error == nil && result.seconds != nil && result.grams != nil)
            app.app.main?.send(.selectSection(.printers))
            app.app.main?.send(.showSlice(source))
            await app.until("the library shows the file") {
                app.app.main?.library.state.opened == result.sliced?.id && app.app.main?.state.section == .models
            }
            #expect(app.app.main?.state.slices.isEmpty == true)
        }

        @Test("The error of a slice comes also after its card closed")
        func errorWithoutCard() async {
            let app = await slicing()
            await app.server.setSlicer(true, failure: "The model is too large")
            app.perform("close")
            await finish(app)
            await app.until("the app tells the error") { app.app.main?.state.slices.count == 1 }
            #expect(app.app.main?.state.slices.first?.error?.reason == "The model is too large")
            #expect(app.app.main?.state.slices.first?.sliced == nil)
        }

        @Test("A job that the server forgot has a clear end")
        func forgotten() async {
            let app = await slicing()
            await app.server.fail("slice-jobs/700", status: 404)
            app.perform("close")
            await finish(app)
            await app.until("the app tells the error") {
                app.app.main?.state.slices.first?.error?.kind == .lostSlice
            }
        }

        @Test("Without a slicer there is no slicing")
        func noSlicer() async {
            let app = await Driver()
            await app.server.setSlicer(false)
            app.perform("openShared", text: Self.link)
            await app.until("the card is open") { app.state["step"] == .string("card") }
            app.perform("save")
            await app.until("the server has no slicer") { app.state["hasSlicer"] == .bool(false) }
            app.perform("slice")
            #expect(app.state["slice"] == nil)
        }

        @Test("The share extension stops after the import")
        func shareExtension() async throws {
            let server = DemoServer()
            let services = AppServices(transport: server, store: MemorySessionStore())
            let session = try SavedSession(
                address: #require(ServerAddress("bambuddy.local:8000")),
                credential: Credential.none,
            )
            let importer = ImportModel(
                client: services.client(for: session), clock: TestClock(), stopsWhenSaved: true, open: { _ in },
            )
            func until(_ isDone: () -> Bool) async throws {
                for _ in 0 ..< 200 where !isDone() {
                    try await Task.sleep(for: .milliseconds(10))
                }
                try #require(isDone())
            }
            #expect(importer.state.isOpen)
            importer.send(.setLink("A lamp " + Self.link))
            importer.send(.resolve)
            try await until { importer.state.step == .card }
            importer.send(.save)
            try await until { importer.state.step == .saved }
            #expect(importer.state.hasSlicer == nil)
            importer.send(.close)
            #expect(!importer.state.isOpen)
        }

        @Test("Bambu Studio and the browser get their links")
        func outside() async {
            let app = await Driver()
            app.perform("openShared", text: Self.link + "#profileId-455")
            await app.until("the card is open") { app.state["step"] == .string("card") }
            app.perform("openInBrowser")
            app.perform("save")
            await app.until("the file is saved") { app.state["step"] == .string("saved") }
            app.perform("openInStudio")
            await app.until("both links are open") { app.opened.urls.count == 2 }
            #expect(app.opened.urls.first?.absoluteString == "https://makerworld.com/models/10001#profileId-455")
            let studio = app.opened.urls.last?.absoluteString ?? ""
            #expect(studio.hasPrefix("bambustudioopen://http%3A%2F%2Fbambuddy.local%3A8000%2Fapi%2Fv1%2Flibrary"))
            #expect(studio.hasSuffix("Ribbed%2520planter.3mf"))
        }
    }
}
