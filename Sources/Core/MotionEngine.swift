import CoreLocation
import CoreMotion
import Foundation
import Observation
import simd
import UIKit

@Observable
final class MotionEngine: NSObject, CLLocationManagerDelegate {
    private(set) var pitchOffset: CGFloat = 0
    private(set) var rollOffset: CGFloat = 0

    private(set) var worldYaw: Double = 0
    private(set) var worldPitch: Double = 0
    private(set) var worldRoll: Double = 0
    private(set) var compassHeading: Double?

    @ObservationIgnored var orientation: UIInterfaceOrientation = .portrait
    @ObservationIgnored private let manager = CMMotionManager()
    @ObservationIgnored private let locationManager = CLLocationManager()
    @ObservationIgnored private var referenceYaw: Double?
    @ObservationIgnored private var smoothedYaw: Double = 0
    @ObservationIgnored private var smoothedPitch: Double = 0
    @ObservationIgnored private var smoothedRoll: Double = 0

    @ObservationIgnored private let fullTilt = 0.5
    @ObservationIgnored private let parallaxSmoothing: CGFloat = 0.14
    @ObservationIgnored private let worldSmoothing: Double = 0.25

    override init() {
        super.init()
        locationManager.delegate = self
        locationManager.headingFilter = 1.0
    }

    func start() {
        if CLLocationManager.headingAvailable() {
            locationManager.requestWhenInUseAuthorization()
            locationManager.startUpdatingHeading()
        }
        guard manager.isDeviceMotionAvailable, !manager.isDeviceMotionActive else { return }
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        let availableFrames = CMMotionManager.availableAttitudeReferenceFrames()
        let frame: CMAttitudeReferenceFrame = availableFrames.contains(.xMagneticNorthZVertical)
            ? .xMagneticNorthZVertical
            : .xArbitraryZVertical

        manager.startDeviceMotionUpdates(using: frame, to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            self.process(motion.attitude)
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        locationManager.stopUpdatingHeading()
        referenceYaw = nil
        pitchOffset = 0
        rollOffset = 0
    }

    func recenter() {
        if let attitude = manager.deviceMotion?.attitude {
            let (yaw, pitch, _) = extractCameraAngles(from: attitude)
            referenceYaw = yaw
            smoothedYaw = 0
            smoothedPitch = pitch
            worldYaw = 0
            worldPitch = pitch
        } else {
            referenceYaw = nil
            smoothedYaw = 0
            worldYaw = 0
        }
        pitchOffset = 0
        rollOffset = 0
    }

    func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        if newHeading.headingAccuracy >= 0 {
            compassHeading = newHeading.trueHeading >= 0 ? newHeading.trueHeading : newHeading.magneticHeading
        }
    }

    private func process(_ attitude: CMAttitude) {
        let (rawYaw, rawPitch, rawRoll) = extractCameraAngles(from: attitude)
        if referenceYaw == nil {
            referenceYaw = rawYaw
            smoothedYaw = 0
            smoothedPitch = rawPitch
            smoothedRoll = rawRoll
        }

        let baseYaw = referenceYaw ?? 0
        let targetYaw = Self.normalizeAngle(rawYaw - baseYaw)
        let yawDelta = Self.normalizeAngle(targetYaw - smoothedYaw)

        smoothedYaw = Self.normalizeAngle(smoothedYaw + yawDelta * worldSmoothing)
        smoothedPitch = smoothedPitch + (rawPitch - smoothedPitch) * worldSmoothing
        smoothedRoll = smoothedRoll + (rawRoll - smoothedRoll) * worldSmoothing

        if abs(smoothedYaw - worldYaw) > 0.0003 { worldYaw = smoothedYaw }
        if abs(smoothedPitch - worldPitch) > 0.0003 { worldPitch = smoothedPitch }
        if abs(smoothedRoll - worldRoll) > 0.0003 { worldRoll = smoothedRoll }

        let targetParallaxPitch = CGFloat(max(-1, min(1, smoothedPitch / fullTilt)))
        let targetParallaxRoll = CGFloat(max(-1, min(1, -smoothedRoll / fullTilt)))
        let nextPitch = pitchOffset + (targetParallaxPitch - pitchOffset) * parallaxSmoothing
        let nextRoll = rollOffset + (targetParallaxRoll - rollOffset) * parallaxSmoothing

        if abs(nextPitch - pitchOffset) > 0.0005 { pitchOffset = nextPitch }
        if abs(nextRoll - rollOffset) > 0.0005 { rollOffset = nextRoll }
    }

    private func extractCameraAngles(from attitude: CMAttitude) -> (yaw: Double, pitch: Double, roll: Double) {
        let m = attitude.rotationMatrix
        let r = simd_double3x3(
            simd_double3(m.m11, m.m21, m.m31),
            simd_double3(m.m12, m.m22, m.m32),
            simd_double3(m.m13, m.m23, m.m33)
        )

        let forwardWorld = r * simd_double3(0, 0, -1)

        let upDevice: simd_double3
        switch orientation {
        case .landscapeRight: upDevice = simd_double3(1, 0, 0)
        case .landscapeLeft: upDevice = simd_double3(-1, 0, 0)
        default: upDevice = simd_double3(0, 1, 0)
        }
        let upWorld = r * upDevice

        let horizLen = hypot(forwardWorld.x, forwardWorld.y)
        let yaw: Double
        if horizLen > 0.15 {
            yaw = atan2(forwardWorld.y, forwardWorld.x)
        } else {
            let sign: Double = forwardWorld.z > 0 ? -1.0 : 1.0
            yaw = atan2(sign * upWorld.y, sign * upWorld.x)
        }

        let pitch = atan2(forwardWorld.z, max(1e-4, horizLen))

        let worldUp = simd_double3(0, 0, 1)
        let rightWorld = simd_normalize(simd_cross(forwardWorld, worldUp))
        let roll: Double
        if simd_length(rightWorld) > 0.01 {
            let orthoUp = simd_cross(rightWorld, forwardWorld)
            roll = atan2(simd_dot(upWorld, rightWorld), simd_dot(upWorld, orthoUp))
        } else {
            roll = 0
        }

        return (yaw, pitch, roll)
    }

    static func normalizeAngle(_ angle: Double) -> Double {
        var a = angle.truncatingRemainder(dividingBy: .pi * 2)
        if a > .pi { a -= .pi * 2 }
        if a < -.pi { a += .pi * 2 }
        return a
    }

    func cardinalDirection(forWorldYaw targetYaw: Double) -> String {
        let deg: Double
        if let heading = compassHeading {
            let relativeDeg = (worldYaw - targetYaw) * 180.0 / .pi
            deg = ((heading + relativeDeg).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        } else {
            let relativeDeg = (-targetYaw) * 180.0 / .pi
            deg = ((relativeDeg).truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        }
        let dirs = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let idx = Int((deg + 22.5) / 45.0) % 8
        return dirs[idx]
    }
}
