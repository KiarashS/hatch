//
//  SiteIconStore.swift
//  Hatch
//
//  The icons of the sites the user opened, one small picture each.
//

import AppKit
import ImageIO
import UniformTypeIdentifiers

struct SiteIconImage {
    let image: NSImage
    /// Covers a whole tile. A tab icon with see-through corners does not.
    let fillsTile: Bool
}

@MainActor
final class SiteIconStore {
    private static let lifetime: TimeInterval = 7 * 24 * 60 * 60

    private let folder: URL
    private var images: [UUID: SiteIconImage] = [:]
    private var tasks: [UUID: Task<Void, Never>] = [:]
    /// Sites asked in this run, so one without an icon is not asked again on
    /// every page.
    private var asked: Set<UUID> = []
    var onChange: (() -> Void)?

    init(folder: URL) { self.folder = folder }

    subscript(id: UUID) -> SiteIconImage? { images[id] }

    /// Reads the saved pictures of `ids` and drops the ones nobody owns.
    func load(_ ids: [UUID]) {
        let known = Set(ids)
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.contentModificationDateKey])) ?? []
        for file in files {
            guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent), known.contains(id),
                  let data = try? Data(contentsOf: file), let picture = Self.picture(from: data) else {
                try? FileManager.default.removeItem(at: file)
                continue
            }
            images[id] = picture
            let saved = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? .distantPast
            if Date().timeIntervalSince(saved) < Self.lifetime { asked.insert(id) }
        }
    }

    func needsIcon(_ id: UUID) -> Bool { !asked.contains(id) }

    /// Fetches the first of `candidates` that is a picture. `isSaved` is false
    /// for a page the user only looked at, which leaves nothing on disk.
    func fetch(_ id: UUID, from candidates: [URL], isSaved: Bool) {
        asked.insert(id)
        tasks[id]?.cancel()
        tasks[id] = Task { [weak self] in
            for url in candidates {
                guard let data = await Self.download(url), !Task.isCancelled, let self else { continue }
                guard let picture = Self.picture(from: data) else { continue }
                self.images[id] = picture
                if isSaved { self.write(data, for: id) }
                self.onChange?()
                break
            }
            if !Task.isCancelled { self?.tasks[id] = nil }
        }
    }

    func forget(_ id: UUID) {
        tasks.removeValue(forKey: id)?.cancel()
        asked.remove(id)
        images[id] = nil
        try? FileManager.default.removeItem(at: file(id))
    }

    func forgetAll() {
        stop()
        asked.removeAll()
        images.removeAll()
        try? FileManager.default.removeItem(at: folder)
    }

    func stop() {
        for task in tasks.values { task.cancel() }
        tasks.removeAll()
    }

    private func file(_ id: UUID) -> URL { folder.appendingPathComponent(id.uuidString + ".png") }

    private func write(_ data: Data, for id: UUID) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? data.write(to: file(id), options: .atomic)
    }

    // MARK: Pictures

    /// Sends no cookies and keeps none: the server learns what it learnt when
    /// the page itself was opened.
    private nonisolated static func download(_ url: URL) async -> Data? {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(from: url),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 2_000_000 else { return nil }
        return thumbnail(of: data)
    }

    /// A PNG of at most 128 pixels, drawn from the largest picture in the file.
    private nonisolated static func thumbnail(of data: Data) -> Data? {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let sides = (0..<CGImageSourceGetCount(source)).map { index -> Int in
            let facts = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any]
            return facts?[kCGImagePropertyPixelWidth] as? Int ?? 0
        }
        guard let side = sides.max(), side >= 16, let index = sides.firstIndex(of: side) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 128,
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary) else { return nil }
        let png = NSMutableData()
        guard let target = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(target, image, nil)
        return CGImageDestinationFinalize(target) ? png as Data : nil
    }

    private static func picture(from data: Data) -> SiteIconImage? {
        guard let bitmap = NSBitmapImageRep(data: data), bitmap.pixelsWide > 0, bitmap.pixelsHigh > 0 else { return nil }
        let right = bitmap.pixelsWide - 1, bottom = bitmap.pixelsHigh - 1
        let hasSolidCorners = [(0, 0), (right, 0), (0, bottom), (right, bottom)].allSatisfy {
            (bitmap.colorAt(x: $0.0, y: $0.1)?.alphaComponent ?? 0) > 0.95
        }
        let image = NSImage(size: NSSize(width: bitmap.pixelsWide, height: bitmap.pixelsHigh))
        image.addRepresentation(bitmap)
        return SiteIconImage(image: image, fillsTile: hasSolidCorners && bitmap.pixelsWide >= 48)
    }
}
