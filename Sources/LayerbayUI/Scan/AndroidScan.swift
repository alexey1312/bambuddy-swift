#if os(Android)
    import BambuddyAPI
    import BambuddyCore
    import Foundation
    import SkipFuse
    import SwiftUI

    /// The camera and the reader are in `Scan.kt`: Skip has no view for a camera.
    enum AndroidScan {
        /// `Scan.kt` reads the lines in this order.
        static var words: String {
            [
                L("Scan a spool"), L("Close"), L("Point the camera at the code of the label."),
                L("Point the camera at the code, or hold a tag at the phone."), L("NFC is on"),
                L("NFC is off in the settings of the phone."), L("Layerbay cannot use the camera."),
                L("Allow the camera"), L("Show the list of spools"),
            ].joined(separator: "\n")
        }

        static func read(code: String) -> String {
            guard SpoolLabel(code) != nil else { return ScanProblem.otherCode.message }
            Task { @MainActor in AndroidHost.app.main?.scan.send(.readCode(code)) }
            return ""
        }

        @MainActor
        static func start() {
            let context = ProcessInfo.processInfo.dynamicAndroidContext()
            do {
                let package: String = try context.getPackageName()!
                let intent = try AnyDynamicObject(className: "android.content.Intent")
                let _: AnyDynamicObject? = try intent.setClassName(package, "layerbay.ui.ScanActivity")
                // The context is not a screen, so the intent needs the flag for a new task.
                let _: AnyDynamicObject? = try intent.setFlags(0x1000_0000)
                let _: AnyDynamicObject? = try context.startActivity(intent)
            } catch {
                AndroidHost.app.main?.scan.send(.close)
            }
        }
    }
#endif
