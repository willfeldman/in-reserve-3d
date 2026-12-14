import SwiftUI

@main
struct InReserveDemo: App {
    var body: some Scene {
        WindowGroup { DemoView() }
    }
}

struct DemoView: View {
    private static let logo = Bundle.main.url(forResource: "Mark", withExtension: "png")
        .flatMap { UIImage(contentsOfFile: $0.path) } ?? UIImage(systemName: "dumbbell.fill")!

    @State private var exercise = Lift.press
    @State private var camera = MovementCamera()
    @State private var paused = UIAccessibility.isReduceMotionEnabled
    @State private var speed: Float = 1
    @Environment(\.scenePhase) private var phase

    var body: some View {
        VStack(spacing: 20) {
            HStack {
                Image(uiImage: Self.logo).resizable().frame(width: 36, height: 36)
                    .clipShape(RoundedRectangle(cornerRadius: 9)).accessibilityHidden(true)
                Text("In Reserve 3D").font(.headline)
                Spacer()
                Link("Full app", destination: URL(string: "https://inreserve.willfeldman.com/")!)
            }
            Picker("Exercise", selection: $exercise) {
                ForEach(Lift.allCases) { lift in Text(lift.name).tag(lift) }
            }
            .pickerStyle(.menu).font(.headline)
            MovementStage(exercise: exercise, active: phase == .active,
                          speed: paused ? 0 : speed, camera: camera)
                .id(exercise)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(exercise.name)
                .accessibilityAdjustableAction { direction in
                    camera.turn(horizontal: direction == .increment ? 15 : -15, vertical: 0)
                }
            Text("Drag to rotate and tilt. Pinch to zoom.")
                .foregroundStyle(.secondary).font(.subheadline)
            HStack(spacing: 30) {
                Button { camera.reset() } label: {
                    Image(systemName: "arrow.counterclockwise").frame(width: 54, height: 54)
                }.accessibilityLabel("Reset view")
                Button { paused.toggle() } label: {
                    Image(systemName: paused ? "play.fill" : "pause.fill")
                        .frame(width: 62, height: 62).foregroundStyle(.white)
                        .background(.blue, in: Circle())
                }.accessibilityLabel(paused ? "Play" : "Pause")
                Button { speed = speed == 1 ? 0.5 : 1 } label: {
                    Text(speed == 1 ? "1×" : "½×").frame(width: 54, height: 54)
                }.accessibilityLabel(speed == 1 ? "Switch to half speed" : "Switch to normal speed")
            }.font(.title2.bold()).foregroundStyle(.primary)
        }
        .padding(24)
        .background(Color(uiColor: .systemBackground))
        .onChange(of: exercise) { camera = MovementCamera() }
    }
}
