import SceneKit
import SwiftUI
import simd

/// Orthographic side view. X points forward, Y up and Z toward the near limbs.
struct MigrationRunnerView: UIViewRepresentable {
    let cycle: Double

    func makeCoordinator() -> RunnerModel { RunnerModel() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = .multisampling4X
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.camera
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.pose(Float(cycle))
        view.setNeedsDisplay()
    }
}

private typealias V = SIMD3<Float>

final class RunnerModel {
    let scene = SCNScene()
    let camera = SCNNode()
    private let body = SCNNode()
    private static let navy = UIColor(red: 0.09, green: 0.12, blue: 0.24, alpha: 1)
    private static let gold = UIColor(red: 1, green: 0.69, blue: 0.04, alpha: 1)
    private static let skin = UIColor(red: 0.78, green: 0.51, blue: 0.37, alpha: 1)

    private struct Limb {
        let thigh: SCNNode
        let calf: SCNNode
        let shoe: SCNNode
        let upperArm: SCNNode
        let forearm: SCNNode
        let hand: SCNNode
    }
    private var limbs: [Limb] = []

    @discardableResult
    private static func oval(_ parent: SCNNode, _ color: UIColor, _ at: V, _ radii: V) -> SCNNode {
        let mesh = SCNSphere(radius: 1)
        mesh.segmentCount = 24
        mesh.firstMaterial?.diffuse.contents = color
        mesh.firstMaterial?.lightingModel = .blinn
        let node = SCNNode(geometry: mesh)
        parent.addChildNode(node)
        node.simdPosition = at
        node.simdScale = radii
        return node
    }

    /// Elliptical cross sections give the waist and cap a continuous, fitted outline.
    private static func shell(_ parent: SCNNode, _ color: UIColor, rings: [(Float, Float, Float, Float)]) {
        var points: [SCNVector3] = []
        var indices: [Int32] = []
        let sides = 32
        for (level, ring) in rings.enumerated() {
            let (y, centerX, depth, width) = ring
            for side in 0..<sides {
                let angle = 2 * Float.pi * Float(side) / Float(sides)
                points.append(SCNVector3(centerX + depth * cos(angle), y, width * sin(angle)))
                if level > 0 {
                    let bottom = Int32((level - 1) * sides + side)
                    let next = Int32((level - 1) * sides + (side + 1) % sides)
                    let step = Int32(sides)
                    indices += [bottom, bottom + step, next, next, bottom + step, next + step]
                }
            }
        }
        let mesh = SCNGeometry(sources: [SCNGeometrySource(vertices: points)],
                               elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        let material = SCNMaterial()
        material.diffuse.contents = color
        mesh.materials = [material]
        parent.addChildNode(SCNNode(geometry: mesh))
    }

    init() {
        let root = scene.rootNode
        root.addChildNode(body)
        let ink = Self.navy, gold = Self.gold, skin = Self.skin
        Self.shell(body, ink, rings: [
            (0.89, 0.01, 0.07, 0.13), (0.94, 0.015, 0.136, 0.17),
            (1.04, 0.035, 0.146, 0.178)
        ])
        Self.shell(body, gold, rings: [
            (1.035, 0.035, 0.148, 0.18), (1.16, 0.055, 0.15, 0.18),
            (1.32, 0.10, 0.165, 0.192), (1.40, 0.12, 0.154, 0.196),
            (1.46, 0.14, 0.096, 0.116)
        ])
        Self.oval(body, skin, V(0.14, 1.48, 0), V(0.1, 0.12, 0.10))
        Self.oval(body, skin, V(0.20, 1.69, 0), V(0.22, 0.24, 0.215))
        Self.oval(body, skin, V(0.40, 1.67, 0.025), V(0.075, 0.061, 0.068))
        for side: Float in [-1, 1] {
            Self.oval(body, ink, V(0.34, 1.73, side * 0.15), V(0.024, 0.034, 0.019))
            Self.oval(body, skin, V(0.14, 1.68, side * 0.201), V(0.055, 0.066, 0.037))
        }
        Self.shell(body, ink, rings: [
            (1.77, 0.197, 0.217, 0.211), (1.82, 0.197, 0.211, 0.202),
            (1.88, 0.19, 0.17, 0.177), (1.925, 0.185, 0.112, 0.12),
            (1.951, 0.183, 0.002, 0.002)
        ])
        Self.oval(body, ink, V(0.388, 1.779, 0), V(0.112, 0.019, 0.149)).eulerAngles.z = -0.09

        for _ in 0..<2 {
            let shoe = SCNNode()
            root.addChildNode(shoe)
            Self.oval(shoe, ink, V(0.06, 0, 0), V(0.159, 0.088, 0.085))
            Self.oval(shoe, gold, V(0.075, -0.052, 0), V(0.159, 0.04, 0.089))
            limbs.append(Limb(
                thigh: Self.oval(root, ink, .zero, .one), calf: Self.oval(root, skin, .zero, .one),
                shoe: shoe, upperArm: Self.oval(root, skin, .zero, .one),
                forearm: Self.oval(root, skin, .zero, .one), hand: Self.oval(root, skin, .zero, V(0.067, 0.066, 0.066))))
        }
        root.addChildNode(camera)
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = 1.20
        camera.simdPosition = V(1.7, 1.8, 6)
        camera.look(at: SCNVector3(0, 1.05, 0))
        func light(_ type: SCNLight.LightType, _ position: V, _ intensity: CGFloat) {
            let node = SCNNode()
            node.light = SCNLight()
            node.light?.type = type
            node.light?.intensity = intensity
            root.addChildNode(node)
            node.simdPosition = position
            node.look(at: SCNVector3(0, 1, 0))
        }
        light(.ambient, V(0, 2, 2), 410)
        light(.directional, V(3, 6, 4), 900)
    }

    // First three intervals move the planted foot backward; recovery lifts the heel
    // behind the hip before driving the knee and foot forward for the next contact.
    private static let anklePath: [V] = [
        V(0.27, 0.10, 0), V(0.05, 0.09, 0), V(-0.22, 0.10, 0), V(-0.46, 0.19, 0),
        V(-0.57, 0.43, 0), V(-0.37, 0.54, 0), V(0.03, 0.43, 0), V(0.34, 0.25, 0)
    ]

    private func foot(at cycle: Float) -> V {
        let index = cycle * Float(Self.anklePath.count)
        let i = Int(index), t = index - Float(i)
        let path = Self.anklePath
        func sample(_ offset: Int) -> V { path[(i + offset + path.count) % path.count] }
        let a = sample(0), b = sample(1)
        let m = (b - sample(-1)) * 0.5, n = (sample(2) - a) * 0.5
        return a + t * (m + t * ((3 * (b - a) - 2 * m - n) + t * (2 * (a - b) + m + n)))
    }

    private func segment(_ node: SCNNode, _ a: V, _ b: V, _ radius: Float) {
        let delta = b - a
        node.simdPosition = (a + b) / 2
        node.simdOrientation = simd_quatf(from: V(0, 1, 0), to: simd_normalize(delta))
        node.simdScale = V(radius, simd_length(delta) / 2 + radius * 0.6, radius)
    }

    func pose(_ cycle: Float) {
        let bob = -0.045 * sin(4 * .pi * cycle)
        body.simdPosition.y = bob
        for (index, limb) in limbs.enumerated() {
            let side: Float = index == 0 ? -1 : 1
            let t = (cycle + Float(index) * 0.5).truncatingRemainder(dividingBy: 1)
            let hip = V(0.012, 0.957 + bob, side * 0.115)
            var ankle = foot(at: t)
            ankle.z = hip.z
            let delta = ankle - hip
            let bend = sqrt(max(0, 0.474 * 0.474 - simd_length_squared(delta) / 4))
            let knee = (ankle + hip) / 2 + simd_normalize(V(-delta.y, delta.x, 0)) * bend
            segment(limb.thigh, hip, knee, 0.084)
            segment(limb.calf, knee, ankle, 0.067)
            limb.shoe.simdPosition = ankle
            limb.shoe.eulerAngles.z = -0.65 * max(0, sin(2 * .pi * (t - 0.22)))
            let swing = -cos(2 * .pi * (t + 0.09))
            let shoulder = V(0.13, 1.395 + bob, side * 0.184)
            let upperAngle = -0.25 + 0.74 * swing
            let lowerAngle = upperAngle + 1.63
            let elbow = shoulder + V(0.262 * sin(upperAngle), -0.262 * cos(upperAngle), side * 0.028)
            let hand = elbow + V(0.235 * sin(lowerAngle), -0.235 * cos(lowerAngle), 0)
            segment(limb.upperArm, shoulder, elbow, 0.077)
            segment(limb.forearm, elbow, hand, 0.059)
            limb.hand.simdPosition = hand
        }
    }
}

// MARK: - Preview

#Preview {
    MigrationRunnerView(cycle: 0.12).frame(width: 180, height: 190)
}
