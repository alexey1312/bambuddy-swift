import Foundation

/// The color of each type of line in a sliced file. The number is the number of the type in the core.
///
/// Each color has a contrast of 3:1 on the background, and no color is amber: amber asks a person to act.
/// The colors were selected for usual vision and for three types of color blindness.
public enum LineColor: Int, CaseIterable, Sendable {
    case outerWall, innerWall, overhang, topSurface, bottomSurface, infill, solidInfill
    case support, supportInterface, brim, tower, other

    public var light: String {
        switch self {
        case .outerWall: "046EE6"
        case .innerWall: "0F4670"
        case .overhang: "C91FAF"
        case .topSurface: "026750"
        case .bottomSurface: "527578"
        case .infill: "671C9F"
        case .solidInfill: "2F0B58"
        case .support: "646901"
        case .supportInterface: "0A3802"
        case .brim: "808B8F"
        case .tower: "3D3D3D"
        case .other: "2E0D05"
        }
    }

    public var dark: String {
        switch self {
        case .outerWall: "5E8BEF"
        case .innerWall: "74B5FB"
        case .overhang: "EF46B9"
        case .topSurface: "62E9A9"
        case .bottomSurface: "186A71"
        case .infill: "8F3CB1"
        case .solidInfill: "7644F0"
        case .support: "B1EE51"
        case .supportInterface: "83A569"
        case .brim: "7F7F7F"
        case .tower: "B0B3B5"
        case .other: "FFE5EC"
        }
    }
}
