#if os(iOS) || os(macOS)
    import BambuddyCore
    import LocalAuthentication

    /// Face ID, Touch ID or the code of the device.
    public struct SystemLock: DeviceLock {
        public init() {}

        public var isAvailable: Bool {
            LAContext().canEvaluatePolicy(.deviceOwnerAuthentication, error: nil)
        }

        public func confirm() async -> Bool {
            let reason = L("Use your Bambuddy account")
            return await (try? LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason)) ?? false
        }
    }
#endif
