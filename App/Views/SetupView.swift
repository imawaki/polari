import PolariCore
import SwiftUI

struct SetupView: View {
    @EnvironmentObject private var model: AppModel
    @State private var regions: [CaptureRegion] = []
    @State private var dragStart: CGPoint?
    @State private var dragCurrent: CGPoint?
    @State private var kind: RegionKind = .auto

    var body: some View {
        VStack(spacing: 12) {
            Text("setup.title")
                .font(.title.bold())
            Text("setup.body")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            GeometryReader { proxy in
                ZStack {
                    preview
                    ForEach(regions) { region in
                        regionOverlay(region, in: proxy.size)
                    }
                    if let start = dragStart, let current = dragCurrent {
                        rubberBand(from: start, to: current)
                    }
                }
                .contentShape(Rectangle())
                .gesture(dragGesture(in: proxy.size))
            }
            .background(Color.black)
            HStack {
                Picker("setup.kind", selection: $kind) {
                    Text("setup.kind.auto").tag(RegionKind.auto)
                    Text("setup.kind.seven").tag(RegionKind.sevenSegment)
                    Text("setup.kind.lcd").tag(RegionKind.lcd)
                }
                .pickerStyle(.segmented)
            }
            HStack {
                Button("setup.sample") {
                    regions = [
                        CaptureRegion(label: "A", meterName: model.config?.meterName ?? "meter-a", kind: .sevenSegment, rect: PolariCore.NormalizedRect(x: 0.05, y: 0.18, width: 0.40, height: 0.40)),
                        CaptureRegion(label: "B", meterName: model.config?.meterName ?? "meter-b", kind: .lcd, rect: PolariCore.NormalizedRect(x: 0.52, y: 0.20, width: 0.42, height: 0.38))
                    ]
                }
                Spacer()
                Button("setup.clear") { regions = [] }
                Button("setup.save") {
                    model.saveSetup(regions: regions)
                }
                .disabled(regions.isEmpty)
                .buttonStyle(.borderedProminent)
            }
        }
        .padding()
        .onAppear {
            regions = model.setupRegions
        }
    }

    @ViewBuilder
    private var preview: some View {
        if let image = model.previewImage {
            Image(uiImage: image)
                .resizable()
                .scaledToFit()
        } else {
            Color.gray.opacity(0.3)
            Text("setup.waiting_camera")
        }
    }

    private func regionOverlay(_ region: CaptureRegion, in size: CGSize) -> some View {
        let rect = CGRect(
            x: region.rect.x * size.width,
            y: region.rect.y * size.height,
            width: region.rect.width * size.width,
            height: region.rect.height * size.height
        )
        return Rectangle()
            .stroke(Color.green, lineWidth: 2)
            .background(Color.green.opacity(0.12))
            .overlay(alignment: .topLeading) {
                Text(region.label)
                    .font(.caption.bold())
                    .padding(4)
                    .background(.black.opacity(0.6))
            }
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
    }

    private func rubberBand(from start: CGPoint, to current: CGPoint) -> some View {
        let rect = CGRect(
            x: min(start.x, current.x),
            y: min(start.y, current.y),
            width: abs(current.x - start.x),
            height: abs(current.y - start.y)
        )
        return Rectangle()
            .stroke(Color.yellow, lineWidth: 2)
            .frame(width: rect.width, height: rect.height)
            .position(x: rect.midX, y: rect.midY)
    }

    private func dragGesture(in size: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 8)
            .onChanged { value in
                if dragStart == nil { dragStart = value.startLocation }
                dragCurrent = value.location
            }
            .onEnded { value in
                let start = dragStart ?? value.startLocation
                let end = value.location
                dragStart = nil
                dragCurrent = nil
                let rect = PolariCore.NormalizedRect(
                    x: min(start.x, end.x) / size.width,
                    y: min(start.y, end.y) / size.height,
                    width: abs(end.x - start.x) / size.width,
                    height: abs(end.y - start.y) / size.height
                )
                guard rect.isValid else { return }
                let index = regions.count + 1
                regions.append(
                    CaptureRegion(
                        label: "R\(index)",
                        meterName: model.config?.meterName ?? "meter",
                        kind: kind,
                        rect: rect
                    )
                )
            }
    }
}
