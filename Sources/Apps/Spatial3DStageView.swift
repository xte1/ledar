import SceneKit
import SwiftUI
import UIKit

private enum StageTheme: String, CaseIterable, Identifiable {
    case chrome = "Chrome"
    case neon = "Neon"
    case gold = "Gold"
    case glass = "Glass"

    var id: String { rawValue }

    var colors: [UIColor] {
        switch self {
        case .chrome: return [.white, .systemTeal, .lightGray]
        case .neon: return [.systemPink, .systemCyan, .systemPurple]
        case .gold: return [.systemYellow, .systemOrange, .brown]
        case .glass: return [.systemBlue, .systemMint, .white]
        }
    }

    func apply(to material: SCNMaterial, slot: Int) {
        let color = colors[slot % colors.count]
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color
        material.emission.contents = self == .neon ? color.withAlphaComponent(0.6) : UIColor.black
        material.metalness.contents = self == .chrome || self == .gold ? 0.9 : 0.2
        material.roughness.contents = self == .neon ? 0.6 : 0.2
        material.transparency = self == .glass ? 0.55 : 1
    }
}

struct Spatial3DStageView: View {
    @Environment(SpatialState.self) private var spatial
    @Environment(MotionEngine.self) private var motion
    let isActive: Bool

    @State private var theme: StageTheme = .chrome
    @State private var handRotation: CGSize = .zero
    @State private var handLast: CGSize = .zero

    init(isActive: Bool) {
        self.isActive = isActive
    }

    var body: some View {
        let amount = isActive && spatial.parallaxEnabled ? CGFloat(spatial.parallaxSensitivity) : 0

        VStack(spacing: 10) {
            SculptureView(theme: theme,
                          isActive: isActive,
                          shiftX: amount == 0 ? 0 : motion.rollOffset * amount,
                          shiftY: amount == 0 ? 0 : motion.pitchOffset * amount,
                          handRotation: handRotation,
                          resetID: spatial.recenterTrigger)
                .handTarget(onDrag: { _, translation, _ in
                    handRotation.width += translation.width - handLast.width
                    handRotation.height += translation.height - handLast.height
                    handLast = translation
                }, onDragEnd: {
                    handLast = .zero
                })

            Text("Pinch and move to rotate")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 6) {
                ForEach(StageTheme.allCases) { option in
                    Button {
                        theme = option
                    } label: {
                        Text(option.rawValue)
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 38)
                            .background(Color.white.opacity(theme == option ? 0.35 : 0.1), in: Capsule())
                    }
                    .buttonStyle(SpatialPressStyle())
                    .handTap { theme = option }
                }
            }
            .padding([.horizontal, .bottom], 16)
        }
        .onChange(of: theme) { Haptics.tap() }
    }
}

private struct SculptureView: UIViewRepresentable {
    let theme: StageTheme
    let isActive: Bool
    let shiftX: CGFloat
    let shiftY: CGFloat
    let handRotation: CGSize
    let resetID: UUID

    func makeCoordinator() -> Coordinator {
        Coordinator(resetID: resetID)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.cameraNode
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.addGestureRecognizer(UIPanGestureRecognizer(target: context.coordinator,
                                                         action: #selector(Coordinator.pan(_:))))
        view.addGestureRecognizer(UIPinchGestureRecognizer(target: context.coordinator,
                                                           action: #selector(Coordinator.pinch(_:))))
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        let coordinator = context.coordinator
        view.isPlaying = isActive
        coordinator.scene.isPaused = !isActive
        coordinator.apply(theme)
        coordinator.rotate(toHandTotal: handRotation)
        coordinator.shiftCamera(x: Float(shiftX), y: Float(shiftY))
        coordinator.reset(ifNeeded: resetID)
    }

    final class Coordinator: NSObject {
        let scene = SCNScene()
        let cameraNode = SCNNode()
        private let sculpture = SCNNode()
        private var materials: [(SCNMaterial, Int)] = []
        private var currentTheme: StageTheme?
        private var resetID: UUID
        private var distance: Float = 9
        private var appliedHandRotation: CGSize = .zero

        init(resetID: UUID) {
            self.resetID = resetID
            super.init()
            buildCameraAndLights()
            buildSculpture()
        }

        private func buildCameraAndLights() {
            let camera = SCNCamera()
            camera.fieldOfView = 45
            cameraNode.camera = camera
            cameraNode.position = SCNVector3(0, 0, distance)
            // Keep the camera aimed at the centre while it shifts with parallax.
            let target = SCNNode()
            scene.rootNode.addChildNode(target)
            cameraNode.constraints = [SCNLookAtConstraint(target: target)]
            scene.rootNode.addChildNode(cameraNode)

            addLight(.ambient, intensity: 350, position: SCNVector3(0, 0, 0))
            addLight(.omni, intensity: 900, position: SCNVector3(5, 6, 8))
            addLight(.omni, intensity: 500, position: SCNVector3(-7, -3, 4))
            scene.lightingEnvironment.contents = UIColor(white: 0.6, alpha: 1)
        }

        private func addLight(_ type: SCNLight.LightType, intensity: CGFloat, position: SCNVector3) {
            let light = SCNLight()
            light.type = type
            light.intensity = intensity
            let node = SCNNode()
            node.light = light
            node.position = position
            scene.rootNode.addChildNode(node)
        }

        private func buildSculpture() {
            scene.rootNode.addChildNode(sculpture)

            sculpture.addChildNode(node(SCNSphere(radius: 0.7), slot: 0))

            for index in 0..<3 {
                let ring = node(SCNTorus(ringRadius: 1.2 + CGFloat(index) * 0.45, pipeRadius: 0.07), slot: index + 1)
                ring.eulerAngles = SCNVector3(Float(index) * 1.05, 0, Float(index) * 0.7)
                let axis = SCNVector3(Float(index == 0 ? 1 : 0), Float(index == 1 ? 1 : 0), Float(index == 2 ? 1 : 0))
                let spin = SCNAction.rotate(by: .pi * 2, around: axis, duration: 7 + Double(index) * 3)
                ring.runAction(.repeatForever(spin))
                sculpture.addChildNode(ring)
            }

            let orbit = SCNNode()
            for index in 0..<6 {
                let angle = Float(index) / 6 * .pi * 2
                let cube = node(SCNBox(width: 0.28, height: 0.28, length: 0.28, chamferRadius: 0.06), slot: index)
                cube.position = SCNVector3(cos(angle) * 2.6, 0, sin(angle) * 2.6)
                orbit.addChildNode(cube)
            }
            orbit.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 14)))
            sculpture.addChildNode(orbit)
        }

        private func node(_ geometry: SCNGeometry, slot: Int) -> SCNNode {
            let material = SCNMaterial()
            geometry.materials = [material]
            materials.append((material, slot))
            return SCNNode(geometry: geometry)
        }

        func apply(_ theme: StageTheme) {
            guard theme != currentTheme else { return }
            currentTheme = theme
            for (material, slot) in materials {
                theme.apply(to: material, slot: slot)
            }
        }

        func rotate(toHandTotal total: CGSize) {
            sculpture.eulerAngles.y += Float(total.width - appliedHandRotation.width) * 0.012
            sculpture.eulerAngles.x += Float(total.height - appliedHandRotation.height) * 0.012
            appliedHandRotation = total
        }

        func shiftCamera(x: Float, y: Float) {
            cameraNode.position = SCNVector3(x * 1.5, -y * 1.5, distance)
        }

        func reset(ifNeeded newID: UUID) {
            guard newID != resetID else { return }
            resetID = newID
            distance = 9
            sculpture.eulerAngles = SCNVector3(0, 0, 0)
            cameraNode.position = SCNVector3(0, 0, distance)
        }

        @objc func pan(_ gesture: UIPanGestureRecognizer) {
            let translation = gesture.translation(in: gesture.view)
            sculpture.eulerAngles.y += Float(translation.x) * 0.01
            sculpture.eulerAngles.x += Float(translation.y) * 0.01
            gesture.setTranslation(.zero, in: gesture.view)
        }

        @objc func pinch(_ gesture: UIPinchGestureRecognizer) {
            distance = max(5, min(18, distance / Float(gesture.scale)))
            cameraNode.position.z = distance
            gesture.scale = 1
        }
    }
}
