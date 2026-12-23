import Testing

/// All behavior suites. They run one after the other: they share the main actor, and simulated time needs a quiet one.
@Suite("Behavior", .serialized)
enum BehaviorTests {}
