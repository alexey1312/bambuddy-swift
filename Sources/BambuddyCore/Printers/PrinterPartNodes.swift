import BambuddyAPI
import ReflexKit

extension PrinterCareModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "care",
            state: state,
            actions: [
                IntrospectionAction("closeTasks") { self.send(.closeTasks) },
                IntrospectionAction("requestDone", "id", Int.self) { self.send(.requestDone($0)) },
                IntrospectionAction("confirmDone") { self.send(.confirmDone) },
                IntrospectionAction("cancelDone") { self.send(.cancelDone) },
                IntrospectionAction("dismissCareError") { self.send(.dismissError) },
            ],
        )
    }
}

extension CalibrationModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "calibration",
            state: state,
            actions: [
                IntrospectionAction("togglePart", "part", CalibrationPart.self) { self.send(.toggle($0)) },
                IntrospectionAction("requestCalibration") { self.send(.request) },
                IntrospectionAction("confirmCalibration") { self.send(.confirm) },
                IntrospectionAction("cancelCalibration") { self.send(.cancel) },
                IntrospectionAction("dismissCalibrationError") { self.send(.dismissError) },
            ],
        )
    }
}

extension FirmwareModel: IntrospectionProviding {
    public var introspectionNode: IntrospectionNode {
        IntrospectionNode(
            name: "firmware",
            state: state,
            actions: [IntrospectionAction("refreshFirmware") { self.send(.refresh) }],
        )
    }
}
