import Observation
import SwiftUI
import UIKit

struct SpatialWorldAnchor: Codable, Equatable {
    var yaw: Double
    var pitch: Double
    var scale: CGFloat = 1.0
    var isAnchored: Bool = true
}

struct SpatialWindowGeometry: Codable, Equatable {
    var x: CGFloat
    var y: CGFloat
    var width: CGFloat
    var height: CGFloat
    var scale: CGFloat = 1.0

    static func initial(in bounds: CGSize, index: Int = 0) -> SpatialWindowGeometry {
        let width = max(270, min(bounds.width * 0.76, 740))
        let height = max(290, min(bounds.height * 0.65, 660))
        let step = CGFloat(index % 5) * 18
        return .init(x: step, y: step, width: width, height: height, scale: 1.0)
    }

    func clamped(to bounds: CGSize) -> SpatialWindowGeometry {
        let minWidth: CGFloat = 240
        let minHeight: CGFloat = 210
        let w = min(max(minWidth, width), max(minWidth, bounds.width - 12))
        let h = min(max(minHeight, height), max(minHeight, bounds.height - 12))
        let maxX = max(0, (bounds.width - w) / 2)
        let maxY = max(0, (bounds.height - h) / 2)
        let clampedScale = min(max(0.55, scale), 1.65)
        return .init(
            x: min(max(-maxX, x), maxX),
            y: min(max(-maxY, y), maxY),
            width: w,
            height: h,
            scale: clampedScale
        )
    }
}

enum SpatialAppID: String, CaseIterable, Identifiable {
    case launcher, browser, youtube, notes, stage3d, media
    case calculator, photos, maps, draw, clock, calendar, game

    var id: String { rawValue }

    var title: String {
        switch self {
        case .launcher: return "Home"
        case .browser: return "Browser"
        case .youtube: return "YouTube"
        case .calculator: return "Calculator"
        case .photos: return "Photos"
        case .maps: return "Maps"
        case .draw: return "Draw"
        case .clock: return "Clock"
        case .calendar: return "Calendar"
        case .game: return "XO"
        case .notes: return "Notes"
        case .stage3d: return "3D Stage"
        case .media: return "Media"
        }
    }

    var symbol: String {
        switch self {
        case .launcher: return "circle.grid.3x3.fill"
        case .browser: return "safari"
        case .youtube: return "play.rectangle.fill"
        case .calculator: return "plus.forwardslash.minus"
        case .photos: return "photo.on.rectangle"
        case .maps: return "map.fill"
        case .draw: return "scribble.variable"
        case .clock: return "clock.fill"
        case .calendar: return "calendar"
        case .game: return "number"
        case .notes: return "note.text"
        case .stage3d: return "cube.transparent"
        case .media: return "play.circle.fill"
        }
    }

    var isWeb: Bool { self == .browser || self == .youtube }

    var tint: Color {
        switch self {
        case .launcher: return .blue
        case .browser: return .cyan
        case .youtube: return .red
        case .calculator: return .gray
        case .photos: return .green
        case .maps: return .mint
        case .draw: return .indigo
        case .clock: return .teal
        case .calendar: return .red
        case .game: return .brown
        case .notes: return .orange
        case .stage3d: return .purple
        case .media: return .pink
        }
    }
}

enum SpatialEnvironment: String, CaseIterable, Identifiable {
    case auroraDark, deepCosmos, minimalStudio, cameraPassthrough
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auroraDark: return "Aurora Dark"
        case .deepCosmos: return "Deep Cosmos"
        case .minimalStudio: return "Studio"
        case .cameraPassthrough: return "Passthrough"
        }
    }
    var symbol: String {
        switch self {
        case .auroraDark: return "sparkles"
        case .deepCosmos: return "moon.stars.fill"
        case .minimalStudio: return "square.on.square"
        case .cameraPassthrough: return "camera.fill"
        }
    }
}

@Observable
final class SpatialState {
    private let geometryDefaultsKey = "VisionSpatial.WindowGeometry.v5"
    private let anchorsDefaultsKey = "VisionSpatial.WorldAnchors.v5"

    var activeApp: SpatialAppID = .launcher
    var openWindows: [SpatialAppID] = [.launcher]
    var minimizedWindows: Set<SpatialAppID> = []

    var windowGeometry: [String: SpatialWindowGeometry] = [:] {
        didSet { persistWindowGeometry() }
    }

    var worldAnchors: [String: SpatialWorldAnchor] = [:] {
        didSet { persistWorldAnchors() }
    }

    var environmentMode: SpatialEnvironment = .cameraPassthrough
    var handTrackingEnabled = true
    var dwellClickEnabled = true
    var handReach = 1.3
    var pinchSensitivity = 0.38
    var parallaxEnabled = true
    var parallaxSensitivity = 1.0
    var worldAnchoringEnabled = true
    var windowDepthScale = 1.0
    var windowOpacity = 0.9
    var showReticle = true
    var showControlCenter = false
    var hapticsEnabled = true { didSet { Haptics.isEnabled = hapticsEnabled } }
    var recenterTrigger = UUID()
    private var lastVirtualEnvironment: SpatialEnvironment = .auroraDark

    static let horizontalFOV: Double = 1.15
    static let verticalFOV: Double = 1.45

    init() {
        if let data = UserDefaults.standard.data(forKey: geometryDefaultsKey),
           let saved = try? JSONDecoder().decode([String: SpatialWindowGeometry].self, from: data) {
            windowGeometry = saved
        }
        if let data = UserDefaults.standard.data(forKey: anchorsDefaultsKey),
           let saved = try? JSONDecoder().decode([String: SpatialWorldAnchor].self, from: data) {
            worldAnchors = saved
        }
    }

    var isPassthroughOn: Bool {
        get { environmentMode == .cameraPassthrough }
        set {
            if newValue { select(.cameraPassthrough) }
            else if environmentMode == .cameraPassthrough { environmentMode = lastVirtualEnvironment }
        }
    }

    func select(_ environment: SpatialEnvironment) {
        if environment != .cameraPassthrough { lastVirtualEnvironment = environment }
        environmentMode = environment
    }

    func geometry(for app: SpatialAppID, in bounds: CGSize) -> SpatialWindowGeometry {
        (windowGeometry[app.rawValue] ?? .initial(in: bounds, index: openWindows.firstIndex(of: app) ?? 0)).clamped(to: bounds)
    }

    func setGeometry(_ geometry: SpatialWindowGeometry, for app: SpatialAppID, in bounds: CGSize) {
        windowGeometry[app.rawValue] = geometry.clamped(to: bounds)
    }

    func isAnchored(_ app: SpatialAppID) -> Bool {
        guard worldAnchoringEnabled else { return false }
        return worldAnchors[app.rawValue]?.isAnchored ?? false
    }

    func anchor(for app: SpatialAppID) -> SpatialWorldAnchor? {
        worldAnchors[app.rawValue]
    }

    func ensureAnchored(_ app: SpatialAppID, currentYaw: Double, currentPitch: Double, in bounds: CGSize) {
        if worldAnchors[app.rawValue] == nil {
            let geo = geometry(for: app, in: bounds)
            let angularOffsetX = -Double(geo.x / max(1, bounds.width)) * Self.horizontalFOV
            let angularOffsetY = -Double(geo.y / max(1, bounds.height)) * Self.verticalFOV
            worldAnchors[app.rawValue] = SpatialWorldAnchor(
                yaw: MotionEngine.normalizeAngle(currentYaw + angularOffsetX),
                pitch: max(-1.35, min(1.35, currentPitch + angularOffsetY)),
                scale: geo.scale,
                isAnchored: true
            )
        }
    }

    func togglePin(for app: SpatialAppID, currentYaw: Double, currentPitch: Double, in bounds: CGSize) {
        if var existing = worldAnchors[app.rawValue] {
            existing.isAnchored.toggle()
            worldAnchors[app.rawValue] = existing
            if !existing.isAnchored {
                var geo = geometry(for: app, in: bounds)
                geo.x = 0
                geo.y = 0
                setGeometry(geo, for: app, in: bounds)
            }
        } else {
            ensureAnchored(app, currentYaw: currentYaw, currentPitch: currentPitch, in: bounds)
        }
    }

    func updateAnchorPosition(for app: SpatialAppID, newYaw: Double, newPitch: Double) {
        guard var existing = worldAnchors[app.rawValue] else { return }
        existing.yaw = MotionEngine.normalizeAngle(newYaw)
        existing.pitch = max(-1.35, min(1.35, newPitch))
        existing.isAnchored = true
        worldAnchors[app.rawValue] = existing
    }

    func adjustScale(by delta: CGFloat, for app: SpatialAppID, in bounds: CGSize) {
        var geo = geometry(for: app, in: bounds)
        geo.scale = min(max(0.55, geo.scale + delta), 1.65)
        setGeometry(geo, for: app, in: bounds)
        if var existing = worldAnchors[app.rawValue] {
            existing.scale = geo.scale
            worldAnchors[app.rawValue] = existing
        }
    }

    func setScale(_ newScale: CGFloat, for app: SpatialAppID, in bounds: CGSize) {
        var geo = geometry(for: app, in: bounds)
        geo.scale = min(max(0.55, newScale), 1.65)
        setGeometry(geo, for: app, in: bounds)
        if var existing = worldAnchors[app.rawValue] {
            existing.scale = geo.scale
            worldAnchors[app.rawValue] = existing
        }
    }

    func activate(_ app: SpatialAppID) {
        guard openWindows.contains(app) else { return }
        minimizedWindows.remove(app)
        activeApp = app
        showControlCenter = false
        if let index = openWindows.firstIndex(of: app) {
            openWindows.append(openWindows.remove(at: index))
        }
    }

    func open(_ app: SpatialAppID, currentYaw: Double = 0, currentPitch: Double = 0, bounds: CGSize = .zero) {
        if !openWindows.contains(app) {
            openWindows.append(app)
        }
        minimizedWindows.remove(app)
        activeApp = app
        showControlCenter = false
        if worldAnchoringEnabled && worldAnchors[app.rawValue] == nil {
            worldAnchors[app.rawValue] = SpatialWorldAnchor(
                yaw: MotionEngine.normalizeAngle(currentYaw),
                pitch: max(-1.35, min(1.35, currentPitch)),
                scale: 1.0,
                isAnchored: true
            )
        }
    }

    func minimize(_ app: SpatialAppID? = nil) {
        let target = app ?? activeApp
        minimizedWindows.insert(target)
        activeApp = openWindows.reversed().first(where: { !minimizedWindows.contains($0) }) ?? .launcher
    }

    func close(_ app: SpatialAppID) {
        guard app != .launcher else { return }
        openWindows.removeAll { $0 == app }
        minimizedWindows.remove(app)
        windowGeometry[app.rawValue] = nil
        worldAnchors[app.rawValue] = nil
        if activeApp == app {
            activeApp = openWindows.reversed().first(where: { !minimizedWindows.contains($0) }) ?? .launcher
        }
    }

    func recenter() {
        windowGeometry = [:]
        worldAnchors = [:]
        recenterTrigger = UUID()
    }

    private func persistWindowGeometry() {
        guard let data = try? JSONEncoder().encode(windowGeometry) else { return }
        UserDefaults.standard.set(data, forKey: geometryDefaultsKey)
    }

    private func persistWorldAnchors() {
        guard let data = try? JSONEncoder().encode(worldAnchors) else { return }
        UserDefaults.standard.set(data, forKey: anchorsDefaultsKey)
    }

    func resetAllSettings() {
        select(.cameraPassthrough)
        handTrackingEnabled = true
        dwellClickEnabled = true
        handReach = 1.3
        pinchSensitivity = 0.38
        parallaxEnabled = true
        parallaxSensitivity = 1.0
        worldAnchoringEnabled = true
        windowDepthScale = 1.0
        windowOpacity = 0.9
        showReticle = true
        hapticsEnabled = true
        recenter()
    }
}

enum Haptics {
    static var isEnabled = true
    static func tap() { impact(.light) }
    static func heavy() { impact(.medium) }
    private static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        guard isEnabled else { return }
        Task { @MainActor in UIImpactFeedbackGenerator(style: style).impactOccurred() }
    }
}
