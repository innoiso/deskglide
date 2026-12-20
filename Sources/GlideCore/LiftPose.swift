/// The two examples repeat the same gesture so each works on its own.
public struct LiftPose {
    public enum Support: String {
        case box, lid
    }

    public static let exampleDuration = 4.5
    public static let stillTime = 1.8
    public let support: Support
    public let lift, supportOffset, glide, light: Double
    public let step: Int

    public init(seconds: Double) {
        let cycle = max(0, seconds).truncatingRemainder(dividingBy: 2 * Self.exampleDuration)
        support = cycle < Self.exampleDuration ? .box : .lid
        let t = cycle.truncatingRemainder(dividingBy: Self.exampleDuration)
        func ease(_ a: Double, _ b: Double) -> Double {
            let u = min(1, max(0, (t - a) / (b - a)))
            return u * u * (3 - 2 * u)
        }
        lift =
            43 - 69 * ease(0.05, 0.58) + 26 * ease(1.06, 1.38)
            - 26 * ease(3.50, 3.73) + 69 * ease(4.03, 4.43)
        supportOffset = 245 * (1 - ease(0.53, 1.05) + ease(3.73, 4.05))
        light = ease(1.35, 1.62) - ease(3.31, 3.50)
        glide = 22 * (-ease(1.9, 2.26) + 1.4 * ease(2.26, 2.88) - 0.4 * ease(2.88, 3.28))
        step = t < 1.3 || t > 3.5 ? 1 : t < 1.91 ? 2 : 3
    }
}
