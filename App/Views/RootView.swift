import SwiftUI

struct RootView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        Group {
            switch model.screen {
            case .missingConfiguration:
                ConfigMissingView()
            case .setup:
                SetupView()
            case .capture:
                CaptureView()
            case .moved:
                MovedView()
            }
        }
        .background(Color.black.ignoresSafeArea())
    }
}

struct ConfigMissingView: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("config.title")
                .font(.largeTitle.bold())
            Text("config.body")
                .font(.body)
            Text("config.keys")
                .font(.footnote.monospaced())
                .foregroundStyle(.secondary)
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}

struct MovedView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(spacing: 20) {
            Text("moved.title")
                .font(.largeTitle.bold())
            Text("moved.body")
                .multilineTextAlignment(.center)
            Button("moved.action") {
                model.beginSetupAgain()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(32)
    }
}
