enum Lift: String, CaseIterable, Identifiable {
    case press = "dumbbell-bench-press"
    case squat = "dumbbell-goblet-squat"
    case curl = "barbell-curl"

    var id: String { rawValue }
    var name: String {
        switch self {
        case .press: "Dumbbell bench press"
        case .squat: "Goblet squat"
        case .curl: "Barbell curl"
        }
    }
}
