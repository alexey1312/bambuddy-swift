#if os(Android)
    import Android
    import BambuddyAPI
    import BambuddyCore
    import Foundation

    /// The library of Tailscale in the APK. `scripts/build_tailnet_android.sh` makes it. An app without it also works.
    final class AndroidTailnet: TailnetLibrary, @unchecked Sendable {
        private typealias Make = @convention(c) () -> Int32
        private typealias Act = @convention(c) (Int32) -> Int32
        private typealias SetNumber = @convention(c) (Int32, Int32) -> Int32
        private typealias SetText = @convention(c) (Int32, UnsafePointer<CChar>) -> Int32
        private typealias UseFolder = @convention(c) (UnsafePointer<CChar>) -> Void
        private typealias Loopback = @convention(c) (
            Int32, UnsafeMutablePointer<CChar>, Int, UnsafeMutablePointer<CChar>, UnsafeMutablePointer<CChar>,
        ) -> Int32
        private typealias Status = @convention(c) (
            Int32, UnsafeMutablePointer<UnsafeMutablePointer<CChar>?>,
        ) -> Int32

        private let make: Make
        private let begin: Act
        private let end: Act
        private let setLog: SetNumber
        private let setFolder: SetText
        private let useFolder: UseFolder
        private let setName: SetText
        private let setControl: SetText
        private let loopback: Loopback
        private let readStatus: Status
        /// Only the actor `TailnetNode` uses the library, one call after the other.
        private var handle: Int32?

        /// nil when the APK has no library.
        init?() {
            guard let library = dlopen("libtailnet.so", RTLD_NOW) else { return nil }
            func function<Function>(_ name: String, _: Function.Type) -> Function? {
                dlsym(library, name).map { unsafeBitCast($0, to: Function.self) }
            }
            guard let make = function("tailscale_new", Make.self), let begin = function("tailscale_start", Act.self),
                  let end = function("tailscale_close", Act.self), let setLog = function(
                      "tailscale_set_logfd",
                      SetNumber.self,
                  ),
                  let setFolder = function("tailscale_set_dir", SetText.self),
                  let useFolder = function("layerbay_set_folder", UseFolder.self),
                  let setName = function("tailscale_set_hostname", SetText.self),
                  let setControl = function("tailscale_set_control_url", SetText.self),
                  let loopback = function("tailscale_loopback", Loopback.self),
                  let readStatus = function("tailscale_status_json", Status.self)
            else { return nil }
            self.make = make
            self.begin = begin
            self.end = end
            self.setLog = setLog
            self.setFolder = setFolder
            self.useFolder = useFolder
            self.setName = setName
            self.setControl = setControl
            self.loopback = loopback
            self.readStatus = readStatus
        }

        func start(folder: String, control: String?) throws {
            useFolder(folder)
            let made = make()
            _ = setLog(made, -1)
            _ = setFolder(made, folder)
            _ = setName(made, "layerbay")
            if let control {
                _ = setControl(made, control)
            }
            guard begin(made) == 0 else {
                _ = end(made)
                throw APIError.unreachable
            }
            handle = made
        }

        func stop() {
            AndroidProxy.set(nil)
            if let handle {
                _ = end(handle)
            }
            handle = nil
        }

        func status() throws -> Data {
            var text: UnsafeMutablePointer<CChar>?
            guard let handle, readStatus(handle, &text) == 0, let text else { throw APIError.unreachable }
            defer { free(text) }
            return Data(bytes: text, count: strlen(text))
        }

        func proxy() throws -> TailnetProxy {
            var address = [CChar](repeating: 0, count: 64)
            var password = [CChar](repeating: 0, count: 33)
            var key = [CChar](repeating: 0, count: 33)
            guard let handle, loopback(handle, &address, 64, &password, &key) == 0,
                  let port = Self.text(address).split(separator: ":").last.flatMap({ UInt16($0) })
            else { throw APIError.unreachable }
            return TailnetProxy(port: port, password: Self.text(password), key: Self.text(key))
        }

        func transport(through proxy: TailnetProxy) -> any BambuddyTransport {
            AndroidProxy.set("socks5h://tsnet:\(proxy.password)@127.0.0.1:\(proxy.port)")
            return URLSessionTransport()
        }

        private static func text(_ characters: [CChar]) -> String {
            String(decoding: characters.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
        }
    }

    /// Foundation has no setting for a proxy on Android. Its library curl reads these variables of the process
    /// for each request. The proxy sends a request to an address outside the network directly.
    enum AndroidProxy {
        private static let name = "ALL_PROXY"

        /// A new variable moves the list of all variables, and a different thread can read it at that moment.
        /// So the variables exist before the first request, and later only a value changes.
        static func prepare() {
            setenv("NO_PROXY", "127.0.0.1,localhost", 1)
            set(nil)
        }

        /// curl reads an empty text as "no proxy".
        static func set(_ address: String?) {
            setenv(name, address ?? "", 1)
        }
    }
#endif
