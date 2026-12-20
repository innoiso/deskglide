import SwiftUI

struct ButtonLayout {
    static let initialHeight = 148.0
    let height, travel, top: CGFloat

    init(available: CGFloat, requested: Double, position: Double) {
        let room = max(0, available)
        height = min(room, min(380, max(88, requested)))
        travel = room - height
        top = travel * min(1, max(0, position))
    }
}

/// Only the keys and their compact control strip take touches during normal use.
/// In edit mode both keys are inert and the desktop pointer is clutched.
struct MouseScreen: View {
    @ObservedObject var model: Controller
    let exit: () -> Void
    @AppStorage("mouse.position") private var position = 0.0
    @AppStorage("mouse.height") private var height = ButtonLayout.initialHeight
    @State private var editing = false
    @State private var dragStart: Double?

    var body: some View {
        GeometryReader { geo in
            let room = max(0, geo.size.height - 174)
            let layout = ButtonLayout(available: room, requested: height, position: position)
            VStack(spacing: 10) {
                MouseKeys(model: model, editing: editing)
                    .frame(height: layout.height)
                    .overlay {
                        if editing {
                            RoundedRectangle(cornerRadius: 20)
                                .strokeBorder(lime, style: StrokeStyle(lineWidth: 1.5, dash: [5, 5]))
                                .contentShape(Rectangle())
                                .gesture(
                                    DragGesture(minimumDistance: 1, coordinateSpace: .global)
                                        .onChanged { value in
                                            if dragStart == nil { dragStart = position }
                                            position = min(
                                                1,
                                                max(
                                                    0,
                                                    (dragStart ?? 0) + value.translation.height
                                                        / max(1, layout.travel)))
                                        }.onEnded { _ in dragStart = nil })
                        }
                    }
                if editing {
                    adjust(layout, maximum: min(380, max(89, room)))
                } else {
                    HStack(spacing: 7) {
                        Button("Exit mode") {
                            model.lift(false)
                            exit()
                        }
                        .accessibilityIdentifier("mouse.exit")
                        Button(model.flashlight ? "Light on" : "Flashlight") { model.light() }
                            .buttonStyle(
                                KeyStyle(
                                    fill: model.flashlight ? .yellow : tile,
                                    ink: model.flashlight ? base : .white)
                            )
                            .disabled(!model.torchAvailable).opacity(model.torchAvailable ? 1 : 0.45)
                        Button("Trackpad") { model.trackpad() }
                            .accessibilityIdentifier("mouse.trackpad")
                        stop
                    }
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 5) {
                            Text(
                                !model.cameraOn
                                    ? "Layout test  ·  Camera off"
                                    : model.armed
                                        ? "●  Camera on  ·  Mac control"
                                        : model.paired ? "●  Camera on  ·  Mac preview" : "●  Camera on  ·  Local"
                            )
                            .foregroundStyle(model.armed ? stopColor : lime)
                            .font(.footnote.weight(.semibold))
                            Text(model.usable ? "Hold both buttons to reposition" : model.hint)
                                .font(.footnote).foregroundStyle(.secondary)
                                .lineLimit(3).minimumScaleFactor(0.85)
                        }
                        Spacer()
                        Button {
                            setEditing(true)
                        } label: {
                            Label("Adjust", systemImage: "arrow.up.and.down")
                        }.frame(width: 96).accessibilityIdentifier("mouse.adjust")
                    }.padding(.horizontal, 2)
                }
            }
            .frame(maxWidth: .infinity)
            .offset(y: layout.top)
        }
        .padding(.top, 4)
        .onDisappear { if editing && model.state == .live { model.lift(false) } }
    }

    private var stop: some View {
        Button("Stop") { model.stop() }
            .buttonStyle(KeyStyle(fill: stopColor.opacity(0.18), ink: stopColor))
            .accessibilityIdentifier("mouse.stop")
    }

    private func setEditing(_ value: Bool) {
        editing = value
        model.lift(value)
    }

    @ViewBuilder private func adjust(_ layout: ButtonLayout, maximum: Double) -> some View {
        VStack(spacing: 4) {
            HStack {
                Text("Position").frame(width: 72, alignment: .leading)
                Slider(value: $position, in: 0...1)
                    .disabled(layout.travel == 0)
                    .accessibilityLabel("Button position")
                    .accessibilityIdentifier("mouse.position")
                Text("\(Int((position * 100).rounded()))%").frame(width: 54, alignment: .trailing)
            }
            HStack {
                Text("Height").frame(width: 72, alignment: .leading)
                Slider(
                    value: Binding(get: { min(maximum, max(88, height)) }, set: { height = $0 }), in: 88...maximum
                )
                .accessibilityLabel("Button height")
                .accessibilityIdentifier("mouse.height")
                Text("\(Int(layout.height.rounded())) pt").frame(width: 54, alignment: .trailing)
            }
        }.font(.footnote.monospacedDigit()).tint(lime)
        HStack {
            Button("Reset") {
                position = 0
                height = ButtonLayout.initialHeight
            }
            Button("Done") { setEditing(false) }
                .buttonStyle(KeyStyle(fill: lime, ink: base))
                .accessibilityIdentifier("mouse.done")
            stop
        }
        Text("Tracking paused  ·  Drag the buttons or use the sliders")
            .font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
    }
}
