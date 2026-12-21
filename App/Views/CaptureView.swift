import SwiftUI

struct CaptureView: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("capture.title")
                    .font(.largeTitle.bold())
                Spacer()
                Text(model.config?.deviceId ?? "")
                    .font(.headline.monospaced())
            }
            Text("\(model.config?.siteName ?? "") / \(model.config?.meterName ?? "")")
                .foregroundStyle(.secondary)
            if let image = model.previewImage {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(maxHeight: 280)
                    .overlay(alignment: .topLeading) {
                        Text("capture.live")
                            .font(.caption.bold())
                            .padding(6)
                            .background(.black.opacity(0.5))
                    }
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("capture.latest")
                    .font(.headline)
                if model.lastReadings.isEmpty {
                    Text("capture.waiting")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.lastReadings, id: \.id) { reading in
                    HStack {
                        Text(reading.label)
                        Spacer()
                        Text(reading.value.isEmpty ? "—" : reading.value)
                            .font(.title.monospacedDigit())
                        Text(String(format: "%.0f%%", reading.confidence * 100))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            HStack {
                VStack(alignment: .leading) {
                    Text(String(format: String(localized: "capture.pending"), model.pendingCount))
                    Text(model.lastUploadMessage)
                        .foregroundStyle(.secondary)
                    Text(model.statusMessage)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("capture.upload_now") {
                    Task { await model.uploadNow() }
                }
            }
        }
        .padding(24)
    }
}
