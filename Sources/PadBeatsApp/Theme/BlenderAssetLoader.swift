import AppKit
import Foundation

/// Loads and caches Blender-rendered 3D UI graphics and seamless hero animation frames
/// from `PadBeats.app/Contents/Resources/Rendered`, falling back to `Assets/Rendered` during `swift run`.
@MainActor
final class BlenderAssetLoader {
    static let shared = BlenderAssetLoader()

    private let renderedRoot: URL?
    private var trackArtCache: [String: NSImage] = [:]
    private var rankCache: [String: NSImage] = [:]
    private var cachedHeroFrames: [NSImage]?

    private init() {
        if let bundleRes = Bundle.main.resourceURL?.appendingPathComponent("Rendered"),
           FileManager.default.fileExists(atPath: bundleRes.path) {
            self.renderedRoot = bundleRes
        } else {
            let cwdURL = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent("Assets/Rendered")
            if FileManager.default.fileExists(atPath: cwdURL.path) {
                self.renderedRoot = cwdURL
            } else {
                self.renderedRoot = nil
            }
        }
    }

    func trackArtworkImage(for songID: String) -> NSImage? {
        if let cached = trackArtCache[songID] { return cached }
        guard let url = renderedRoot?.appendingPathComponent("TrackArt/\(songID).png"),
              let img = NSImage(contentsOf: url) else {
            return nil
        }
        trackArtCache[songID] = img
        return img
    }

    func rankTrophyImage(for rank: String) -> NSImage? {
        let key = rank.lowercased()
        if let cached = rankCache[key] { return cached }
        guard let url = renderedRoot?.appendingPathComponent("Ranks/rank_\(key).png"),
              let img = NSImage(contentsOf: url) else {
            return nil
        }
        rankCache[key] = img
        return img
    }

    func heroAnimationFrames() -> [NSImage] {
        if let cachedHeroFrames { return cachedHeroFrames }
        guard let dir = renderedRoot?.appendingPathComponent("HeroFrames") else {
            cachedHeroFrames = []
            return []
        }
        var frames: [NSImage] = []
        frames.reserveCapacity(36)
        for i in 1...36 {
            let url = dir.appendingPathComponent(String(format: "hero_%04d.png", i))
            if let img = NSImage(contentsOf: url) {
                frames.append(img)
            }
        }
        cachedHeroFrames = frames
        return frames
    }
}
