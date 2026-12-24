import Foundation

enum DemoPictures {
    static func model(_ shape: String) -> Data {
        let text = switch shape {
        case "stand": DemoPictureData.modelstand
        case "tray": DemoPictureData.modeltray
        case "gear": DemoPictureData.modelgear
        case "box": DemoPictureData.modelbox
        case "planter": DemoPictureData.modelplanter
        case "lamp": DemoPictureData.modellamp
        default: DemoPictureData.modelvase
        }
        return Data(base64Encoded: text) ?? Data()
    }

    static func camera(_ shape: String?, part: Double, isOpen: Bool) -> Data {
        let text = switch shape {
        case nil: isOpen ? DemoPictureData.cameraopen : DemoPictureData.cameraempty
        case "box": part < 1 ? DemoPictureData.camerabox62 : DemoPictureData.camerabox100
        default:
            switch part {
            case ..<0.33: DemoPictureData.cameravase20
            case ..<0.58: DemoPictureData.cameravase46
            case ..<0.8: DemoPictureData.cameravase70
            case ..<1: DemoPictureData.cameravase90
            default: DemoPictureData.cameravase100
            }
        }
        return Data(base64Encoded: text) ?? Data()
    }
}
