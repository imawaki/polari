import Foundation

public struct UploadBatchResult: Equatable, Sendable {
    public var uploaded: Int
    public var failed: Int
    public var remaining: Int

    public init(uploaded: Int, failed: Int, remaining: Int) {
        self.uploaded = uploaded
        self.failed = failed
        self.remaining = remaining
    }
}

public struct UploadCoordinator: Sendable {
    public init() {}

    public func uploadPending(
        store: CaptureStore,
        uploader: ObjectUploader,
        index: DeviceIndex?,
        deviceMarker: Data?
    ) async -> UploadBatchResult {
        let pending: [PendingCapture]
        do {
            pending = try store.pendingCaptures()
        } catch {
            return UploadBatchResult(uploaded: 0, failed: 0, remaining: 0)
        }

        var uploaded = 0
        var failed = 0

        for item in pending {
            do {
                let image = try store.loadImageData(for: item)
                let sidecarData = try JSONCoding.encoder.encode(item.sidecar)
                let catalog = CatalogEntry(from: item.sidecar)
                let catalogData = try JSONCoding.encoder.encode(catalog)
                try await uploader.put(key: item.sidecar.imageKey, data: image, contentType: "image/jpeg")
                try await uploader.put(key: item.sidecar.sidecarKey, data: sidecarData, contentType: "application/json")
                try await uploader.put(key: item.sidecar.catalogKey, data: catalogData, contentType: "application/json")
                try store.removeUploaded(id: item.id)
                uploaded += 1
            } catch {
                failed += 1
                try? store.markAttempt(id: item.id, error: String(describing: error))
            }
        }

        if uploaded > 0, let index {
            if let data = try? JSONCoding.encoder.encode(index) {
                let device = ObjectNaming.sanitize(index.deviceId)
                let prefixGuess = pending.first.flatMap { keyPrefix(from: $0.sidecar.catalogKey) } ?? "polari"
                try? await uploader.put(
                    key: "\(prefixGuess)/catalog/\(device)/index.json",
                    data: data,
                    contentType: "application/json"
                )
            }
            if let deviceMarker, let first = pending.first {
                let device = ObjectNaming.sanitize(first.sidecar.deviceId)
                let prefixGuess = keyPrefix(from: first.sidecar.catalogKey) ?? "polari"
                try? await uploader.put(
                    key: "\(prefixGuess)/catalog/devices/\(device).json",
                    data: deviceMarker,
                    contentType: "application/json"
                )
            }
        }

        let remaining = (try? store.pendingCaptures().count) ?? 0
        return UploadBatchResult(uploaded: uploaded, failed: failed, remaining: remaining)
    }

    private func keyPrefix(from catalogKey: String) -> String? {
        let parts = catalogKey.split(separator: "/")
        guard let first = parts.first else { return nil }
        return String(first)
    }
}

public enum RetryPolicy {
    public static func shouldKeepOnDevice(uploadSucceeded: Bool) -> Bool {
        !uploadSucceeded
    }

    public static func nextDelaySeconds(attempts: Int, base: TimeInterval = 5, cap: TimeInterval = 300) -> TimeInterval {
        let exp = min(8, max(0, attempts))
        return min(cap, base * pow(2.0, Double(exp)))
    }
}
