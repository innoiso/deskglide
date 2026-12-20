import GlideCore
import SwiftUI

struct LiftGuide: View {
    let continuing: Bool
    let done: () -> Void
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reducedMotion
    @State private var playing: Bool?
    @State private var started = Date()

    private var running: Bool { playing ?? !reducedMotion }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("MOUSE SETUP").font(.caption.bold()).tracking(1.4).foregroundStyle(lime)
                Spacer()
                Button {
                    started = Date()
                    playing = !running
                } label: {
                    Label(running ? "Pause" : "Replay", systemImage: running ? "pause.circle" : "play.circle")
                        .font(.subheadline).foregroundStyle(sky).frame(minHeight: 44)
                }.accessibilityIdentifier("guide.play")
                if continuing {
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark").frame(width: 44, height: 44)
                    }.foregroundStyle(.secondary).accessibilityLabel("Cancel setup").accessibilityIdentifier(
                        "guide.cancel")
                }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text("Give the camera room").font(.title.bold()).fixedSize(horizontal: false, vertical: true)
                    TimelineView(.animation(minimumInterval: 1 / 30, paused: !running)) { clock in
                        let pose = LiftPose(
                            seconds: running ? clock.date.timeIntervalSince(started) : LiftPose.stillTime)
                        diagram(pose)
                    }.accessibilityHidden(true)
                    step(
                        1, "Choose a smooth support",
                        "Use anything stable that slides easily, like a small box or a wide lid. Start with 2–3 cm of height."
                    )
                    step(
                        2, "Keep the lens clear",
                        "Place the phone screen up with the camera and flashlight hanging over the edge.")
                    step(
                        3, "Slide them together",
                        "Slide both across a printed page. If the image is blurry, try a taller support. If it’s dark, add light."
                    )
                    Text("Prefer to leave the phone flat? Try Trackpad.")
                        .font(.footnote).foregroundStyle(sky).padding(.bottom, 8)
                }.frame(maxWidth: .infinity, alignment: .leading)
            }.scrollBounceBehavior(.basedOnSize)
            Button(continuing ? "Continue" : "Done", action: done)
                .buttonStyle(KeyStyle(fill: lime, ink: base))
                .accessibilityIdentifier("guide.done")
                .padding(.vertical, 12)
        }
        .padding(.horizontal, 22).padding(.top, 14)
        .background(base.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .presentationDragIndicator(.visible)
    }

    private func layer(_ name: String, size: CGSize) -> some View {
        Image(uiImage: UIImage(named: name) ?? UIImage())
            .renderingMode(.original).resizable()
            .frame(width: size.width, height: size.height)
    }

    private func diagram(_ pose: LiftPose) -> some View {
        GeometryReader { box in
            let scale = box.size.width / 360
            ZStack {
                layer("glide-paper", size: box.size)
                layer("glide-" + pose.support.rawValue, size: box.size)
                    .offset(x: (pose.supportOffset + pose.glide) * scale)
                layer("glide-beam", size: box.size).opacity(pose.light).offset(x: pose.glide * scale)
                layer("glide-phone", size: box.size).offset(x: pose.glide * scale, y: pose.lift * scale)
                layer("glide-gap", size: box.size).opacity(pose.light)
                Text("2–3 cm").font(.system(size: 12 * scale, weight: .bold))
                    .foregroundStyle(lime).padding(.horizontal, 6 * scale).padding(.vertical, 3 * scale)
                    .background(base.opacity(0.9), in: Capsule())
                    .position(x: 318 * scale, y: 99 * scale)
                    .offset(x: min(4, max(0, pose.glide * 0.22)) * scale)
                    .opacity(pose.light)
                HStack(spacing: 6) {
                    ForEach(1...3, id: \.self) { index in
                        Capsule().fill(index == pose.step ? lime : .white.opacity(0.24))
                            .frame(width: 23 * scale, height: 3 * scale)
                    }
                }.position(x: 180 * scale, y: 18 * scale)
            }
        }.aspectRatio(360 / 220, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 22))
    }

    private func step(_ number: Int, _ title: String, _ copy: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)").font(.footnote.bold()).frame(width: 28, height: 28)
                .foregroundStyle(lime).background(lime.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(copy).foregroundStyle(.secondary).font(.subheadline)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
