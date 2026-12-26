import BambuddyAPI
import BambuddyCore

extension PrinterSetupProblem {
    /// The title of its page.
    var title: String {
        switch self {
        case .noAnswer: L("The printer does not answer")
        case .sameSerial: L("The printer is already on the server")
        case .uncertain: L("The answer of the server is lost")
        default: L("The check found a problem")
        }
    }

    var message: String {
        switch self {
        case .address: L("This is not an address of a printer. Example: 192.168.1.40")
        case .noAnswer:
            L("The server got no answer, so it did not add the printer.")
        case .wrongCode: L("The printer did not accept the access code. Read it on the display again.")
        case .unclear:
            L("The server cannot connect to the printer. Check the serial number, the access code and the LAN mode.")
        case .sameSerial: L("The server already has a printer with this serial number.")
        case .refused: L("The server did not accept the values. Check each field.")
        case .uncertain:
            L("The answer of the server did not arrive. Try again: the app looks for the printer on the server first.")
        }
    }
}

extension PrinterCheck.Warning {
    var message: String {
        switch self {
        case .files: L("The server cannot send files to this printer now. The start of a print can fail.")
        case .camera: L("The camera of this printer does not answer. Its picture can be missing.")
        }
    }
}
