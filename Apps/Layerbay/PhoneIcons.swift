#if os(iOS)
    import BambuddyCore
    import LayerbayUI
    import SwiftUI
    import UIKit

    /// The icons of `Apps/Layerbay/Icons`. The system keeps the choice, and it shows its own message after a change.
    struct PhoneIcons: IconSwitch {
        func current() -> AppIcon {
            let name = UIApplication.shared.alternateIconName
            return AppIcon.allCases.first { $0 != .classic && $0.file == name } ?? .classic
        }

        func set(_ icon: AppIcon) async throws {
            try await UIApplication.shared.setAlternateIconName(icon == .classic ? nil : icon.file)
        }
    }

    private extension AppIcon {
        /// The name of the Icon Composer document.
        var file: String {
            "AppIcon-\(rawValue)"
        }
    }
#endif
