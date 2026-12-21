import Foundation

public struct PendingCapture: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var sidecar: CaptureSidecar
    public var imageFileName: String
    public var attempts: Int
    public var lastError: String?
    public var createdAt: Date

    public init(id: String, sidecar: CaptureSidecar, imageFileName: String, attempts: Int = 0, lastError: String? = nil, createdAt: Date = Date()) {
        self.id = id
        self.sidecar = sidecar
        self.imageFileName = imageFileName
        self.attempts = attempts
        self.lastError = lastError
        self.createdAt = createdAt
    }
}

public final class CaptureStore: @unchecked Sendable {
    public let directory: URL
    private let fileManager: FileManager
    private let queueURL: URL
    private let setupURL: URL
    private let indexURL: URL
    private let lock = NSLock()

    public init(directory: URL, fileManager: FileManager = .default) throws {
        self.directory = directory
        self.fileManager = fileManager
        self.queueURL = directory.appendingPathComponent("pending.json")
        self.setupURL = directory.appendingPathComponent("setup.json")
        self.indexURL = directory.appendingPathComponent("device-index.json")
        try fileManager.createDirectory(at: directory, withIntermediateDirectories: true)
        try fileManager.createDirectory(at: imagesDirectory, withIntermediateDirectories: true)
    }

    public var imagesDirectory: URL {
        directory.appendingPathComponent("images", isDirectory: true)
    }

    public func imageURL(for capture: PendingCapture) -> URL {
        imagesDirectory.appendingPathComponent(capture.imageFileName)
    }

    public func saveSetup(_ setup: DeviceSetup) throws {
        lock.lock()
        defer { lock.unlock() }
        try JSONCoding.encoder.encode(setup).write(to: setupURL, options: .atomic)
    }

    public func loadSetup() -> DeviceSetup? {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: setupURL) else { return nil }
        return try? JSONCoding.decoder.decode(DeviceSetup.self, from: data)
    }

    public func clearSetup() throws {
        lock.lock()
        defer { lock.unlock() }
        if fileManager.fileExists(atPath: setupURL.path) {
            try fileManager.removeItem(at: setupURL)
        }
        let reference = directory.appendingPathComponent("reference.gray")
        if fileManager.fileExists(atPath: reference.path) {
            try fileManager.removeItem(at: reference)
        }
    }

    public func saveReference(_ image: GrayscaleImage) throws {
        lock.lock()
        defer { lock.unlock() }
        var data = Data()
        var width = UInt32(image.width).littleEndian
        var height = UInt32(image.height).littleEndian
        withUnsafeBytes(of: &width) { data.append(contentsOf: $0) }
        withUnsafeBytes(of: &height) { data.append(contentsOf: $0) }
        data.append(contentsOf: image.pixels)
        try data.write(to: directory.appendingPathComponent("reference.gray"), options: .atomic)
    }

    public func loadReference() -> GrayscaleImage? {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: directory.appendingPathComponent("reference.gray")), data.count >= 8 else {
            return nil
        }
        let width = data.subdata(in: 0..<4).withUnsafeBytes { Int(UInt32(littleEndian: $0.load(as: UInt32.self))) }
        let height = data.subdata(in: 4..<8).withUnsafeBytes { Int(UInt32(littleEndian: $0.load(as: UInt32.self))) }
        let pixels = Array(data.dropFirst(8))
        guard width > 0, height > 0, pixels.count == width * height else { return nil }
        return GrayscaleImage(width: width, height: height, pixels: pixels)
    }

    public func enqueue(imageJPEG: Data, sidecar: CaptureSidecar) throws -> PendingCapture {
        lock.lock()
        defer { lock.unlock() }
        let fileName = "\(sidecar.captureId).jpg"
        try imageJPEG.write(to: imagesDirectory.appendingPathComponent(fileName), options: .atomic)
        var pending = try loadPendingUnlocked()
        let item = PendingCapture(id: sidecar.captureId, sidecar: sidecar, imageFileName: fileName)
        pending.append(item)
        try savePendingUnlocked(pending)
        try appendIndexUnlocked(CatalogEntry(from: sidecar))
        return item
    }

    public func pendingCaptures() throws -> [PendingCapture] {
        lock.lock()
        defer { lock.unlock() }
        return try loadPendingUnlocked()
    }

    public func markAttempt(id: String, error: String?) throws {
        lock.lock()
        defer { lock.unlock() }
        var pending = try loadPendingUnlocked()
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        pending[index].attempts += 1
        pending[index].lastError = error
        try savePendingUnlocked(pending)
    }

    public func removeUploaded(id: String) throws {
        lock.lock()
        defer { lock.unlock() }
        var pending = try loadPendingUnlocked()
        guard let index = pending.firstIndex(where: { $0.id == id }) else { return }
        let item = pending.remove(at: index)
        let url = imagesDirectory.appendingPathComponent(item.imageFileName)
        if fileManager.fileExists(atPath: url.path) {
            try fileManager.removeItem(at: url)
        }
        try savePendingUnlocked(pending)
    }

    public func loadImageData(for capture: PendingCapture) throws -> Data {
        try Data(contentsOf: imageURL(for: capture))
    }

    public func deviceIndex() throws -> DeviceIndex? {
        lock.lock()
        defer { lock.unlock() }
        guard let data = try? Data(contentsOf: indexURL) else { return nil }
        return try JSONCoding.decoder.decode(DeviceIndex.self, from: data)
    }

    public func replaceDeviceIndex(_ index: DeviceIndex) throws {
        lock.lock()
        defer { lock.unlock() }
        try JSONCoding.encoder.encode(index).write(to: indexURL, options: .atomic)
    }

    private func appendIndexUnlocked(_ entry: CatalogEntry) throws {
        var index = (try? JSONCoding.decoder.decode(DeviceIndex.self, from: Data(contentsOf: indexURL)))
            ?? DeviceIndex(deviceId: entry.deviceId, siteName: entry.siteName, meterName: entry.meterName, updatedAt: Date(), entries: [])
        index.entries.removeAll { $0.captureId == entry.captureId }
        index.entries.insert(entry, at: 0)
        if index.entries.count > 500 {
            index.entries = Array(index.entries.prefix(500))
        }
        index.updatedAt = Date()
        index.deviceId = entry.deviceId
        index.siteName = entry.siteName
        index.meterName = entry.meterName
        try JSONCoding.encoder.encode(index).write(to: indexURL, options: .atomic)
    }

    private func loadPendingUnlocked() throws -> [PendingCapture] {
        guard fileManager.fileExists(atPath: queueURL.path) else { return [] }
        let data = try Data(contentsOf: queueURL)
        return try JSONCoding.decoder.decode([PendingCapture].self, from: data)
    }

    private func savePendingUnlocked(_ pending: [PendingCapture]) throws {
        try JSONCoding.encoder.encode(pending).write(to: queueURL, options: .atomic)
    }
}
