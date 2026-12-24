#if os(iOS) || os(macOS) || os(Android)
    import SwiftUI

    /// A slider that stops at each step.
    /// Android draws a mark for each step, and many marks look like noise. So the value goes to its step here.
    struct StepSlider: View {
        let value: Double
        let range: ClosedRange<Double>
        let step: Double
        let onChange: (Double) -> Void

        var body: some View {
            #if os(Android)
                Slider(value: Binding(get: { value }, set: { onChange(Self.snap($0, range, step)) }), in: range)
            #else
                Slider(value: Binding(get: { value }, set: { onChange($0) }), in: range, step: step)
            #endif
        }

        static func snap(_ value: Double, _ range: ClosedRange<Double>, _ step: Double) -> Double {
            let steps = ((value - range.lowerBound) / step).rounded()
            return min(range.lowerBound + steps * step, range.upperBound)
        }
    }
#endif
