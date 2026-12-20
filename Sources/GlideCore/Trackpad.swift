import GlideFlow

/// Discrete actions and relative motion only. Touch locations stay on the phone.
public struct Trackpad {
    private var touch = GlideTouch()
    public static let holdMS = Int(GLIDE_HOLD_MS)

    public init() {}

    public mutating func update(_ fingers: Int, center: Vector = .zero, at ms: Int64) -> (Action, Vector)? {
        let e = glide_touch(&touch, Int32(clamping: fingers), center.x, center.y, ms)
        switch e.action {
        case GLIDE_TOUCH_MOVE: return (.frame, Vector(e.dx, e.dy))
        case GLIDE_TOUCH_LEFT: return (.left, .zero)
        case GLIDE_TOUCH_RIGHT: return (.right, .zero)
        case GLIDE_TOUCH_DRAG: return (.drag, .zero)
        case GLIDE_TOUCH_UP: return (.up, .zero)
        case GLIDE_TOUCH_SCROLL: return (.scroll, Vector(0, e.dy))
        default: return nil
        }
    }
}
