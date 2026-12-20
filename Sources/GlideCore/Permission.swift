public enum Access: Equatable {
    case granted, notDetermined, denied, restricted

    public enum Action { case begin, ask, showSettings, blocked }
    public var action: Action {
        switch self {
        case .granted: return .begin
        case .notDetermined: return .ask
        case .denied: return .showSettings
        case .restricted: return .blocked
        }
    }
}
