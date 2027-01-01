import SwiftUI

@main
struct SRSTrainerApp: App {
    @State private var model = TrainerModel()

    var body: some Scene {
        WindowGroup {
            RootView().environment(model)
        }
    }
}

struct RootView: View {
    @Environment(TrainerModel.self) private var model
    @Environment(\.scenePhase) private var phase
    @State private var window = CGSize.zero
    /// Kept during a session, so it ends on the screen it was started from.
    @State private var path: [TodayScreen.Place] = []

    var body: some View {
        @Bindable var model = model
        ZStack {
            if model.isPracticing { SessionScreen().transition(.opacity) } else { TodayScreen(path: $path).transition(.opacity) }
        }
        .animation(.snappy, value: model.isPracticing)
        .environment(\.windowSize, window)
        .background { Color.clear.onGeometryChange(for: CGSize.self, of: \.size) { window = $0 }.ignoresSafeArea() }
        .tint(.black)
        .task { await model.loadHanja() }
        .onChange(of: phase, initial: true) { if phase == .active { model.refreshDay() } } // it can start out active
        .alert(model.notice?.title ?? "", isPresented: Binding { model.notice != nil } set: { if !$0 { model.notice = nil } }) {
        } message: { Text(model.notice?.message ?? "") }
    }
}
