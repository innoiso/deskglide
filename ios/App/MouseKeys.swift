import SwiftUI

struct MouseKeys: UIViewRepresentable {
    let model: Controller
    var editing = false
    func makeUIView(context: Context) -> KeyRow { KeyRow(model) }
    func updateUIView(_ row: KeyRow, context: Context) {
        if editing && row.isUserInteractionEnabled { row.cancel(keepPaused: true) }
        row.accessibilityElementsHidden = editing
        row.isUserInteractionEnabled = !editing
        row.tracking(model.usable && !editing)
    }
    static func dismantleUIView(_ row: KeyRow, coordinator: ()) { row.cancel() }
}

final class KeyRow: UIStackView {
    let model: Controller
    let left = UIButton(type: .custom), right = UIButton(type: .custom)
    var leftHeld = false, rightHeld = false, chord = false, scrolling = false, blocked = false
    var firstY: CGFloat = 0, lastY: CGFloat = 0
    var timer: Timer?
    init(_ model: Controller) {
        self.model = model
        super.init(frame: .zero)
        distribution = .fillEqually
        spacing = 10
        for key in [left, right] {
            key.layer.cornerRadius = 20
            key.titleLabel?.font = .systemFont(ofSize: 24, weight: .semibold)
            key.addTarget(self, action: #selector(began(_:event:)), for: .touchDown)
            key.addTarget(self, action: #selector(ended(_:)), for: [.touchUpInside, .touchUpOutside])
            key.addTarget(self, action: #selector(cancelled(_:)), for: .touchCancel)
            addArrangedSubview(key)
        }
        right.addTarget(self, action: #selector(moved(_:event:)), for: [.touchDragInside, .touchDragOutside])
        render()
    }
    required init(coder: NSCoder) { fatalError("Use init(model)") }
    private var authorization = false
    func render() {
        let activeDrag = model.dragging
        for key in [left, right] {
            let primary = key === left
            let pressed = primary ? leftHeld : rightHeld
            let title = chord ? "Lift" : primary ? activeDrag ? "Drag" : "Left" : scrolling ? "Scroll" : "Right"
            let accent =
                primary
                ? UIColor(red: 0.745, green: 0.969, blue: 0.465, alpha: 1)
                : UIColor(red: 0.61, green: 0.73, blue: 1, alpha: 1)
            let help = primary ? "Hold to drag" : "Swipe to scroll"
            if key.accessibilityValue == title && key.isSelected == pressed { continue }
            key.isSelected = pressed
            key.accessibilityLabel = primary ? "Left button" : "Right button"
            key.accessibilityHint = help
            key.accessibilityIdentifier = primary ? "mouse.left" : "mouse.right"
            key.accessibilityValue = title
            var configuration = UIButton.Configuration.plain()
            configuration.baseForegroundColor = pressed ? .black : .white
            key.tintColor = pressed ? .black : .white
            configuration.title = title
            configuration.subtitle = pressed ? nil : help
            configuration.titleAlignment = .center
            configuration.titlePadding = 6
            configuration.titleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
                var result = input
                result.font = UIFont.systemFont(ofSize: 25, weight: .semibold)
                result.foregroundColor = pressed ? .black : .white
                return result
            }
            configuration.subtitleTextAttributesTransformer = UIConfigurationTextAttributesTransformer { input in
                var result = input
                result.font = UIFont.systemFont(ofSize: 13, weight: .medium)
                result.foregroundColor = accent
                return result
            }
            key.configuration = configuration
            key.backgroundColor =
                pressed
                ? accent : UIColor(red: 0.1, green: primary ? 0.17 : 0.15, blue: primary ? 0.18 : 0.22, alpha: 1)
        }
    }
    @objc func began(_ sender: UIButton, event: UIEvent) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        press(sender, y: event.touches(for: sender)?.first?.location(in: sender).y ?? 0)
    }
    func press(_ sender: UIButton, y: CGFloat) {
        if !model.usable { blocked = true }
        if sender === left {
            leftHeld = true
            timer = Timer.scheduledTimer(withTimeInterval: 0.22, repeats: false) { [weak self] _ in
                guard let self, self.leftHeld, !self.blocked, !self.chord else { return }
                self.model.gesture(.drag)
                self.render()
            }
        } else {
            rightHeld = true
            firstY = y
            lastY = firstY
        }
        if leftHeld && rightHeld {
            timer?.invalidate()
            chord = true
            model.lift(true)
        }
        render()
    }
    @objc func moved(_ sender: UIButton, event: UIEvent) {
        guard let y = event.touches(for: sender)?.first?.location(in: sender).y else { return }
        moveRight(to: y)
    }
    func moveRight(to y: CGFloat) {
        guard rightHeld, !chord, !blocked, scrolling || abs(y - firstY) > 6 else { return }
        scrolling = true
        let distance = Int((lastY - y).rounded())
        guard distance != 0 else { return }
        model.gesture(.scroll, scroll: min(80, max(-80, distance)))
        lastY = y
        render()
    }
    func tracking(_ valid: Bool) {
        let authChanged = authorization != model.armed
        authorization = model.armed
        if (!valid || authChanged) && !chord && (leftHeld || rightHeld) {
            blocked = true
            timer?.invalidate()
        }
        render()
    }
    @objc func cancelled(_ sender: UIButton) {
        blocked = true
        ended(sender)
    }
    @objc func ended(_ sender: UIButton) {
        if sender === left {
            timer?.invalidate()
            if model.dragging { model.release() } else if leftHeld && !blocked && !chord { model.gesture(.left) }
            leftHeld = false
        } else {
            if rightHeld && !blocked && !chord && !scrolling { model.gesture(.right) }
            rightHeld = false
            scrolling = false
        }
        if !leftHeld && !rightHeld {
            if chord { model.lift(false) }
            chord = false
            blocked = false
        }
        render()
    }
    func cancel(keepPaused: Bool = false) {
        // Entering Adjust while holding both keys must keep the camera clutched.
        if keepPaused { chord = false }
        cancelled(left)
        cancelled(right)
    }
}
