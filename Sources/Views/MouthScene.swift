import SceneKit
import UIKit

/// Boca 3D procedural (sin modelos externos): dos arcadas con 16 dientes cada una,
/// encías, lengua y un cepillo animado. La cámara se coloca sola mirando la zona activa,
/// por fuera para la cara exterior y desde el lado opuesto de la boca para la interior.
///
/// Convención: la boca se ve "como en un espejo", igual que antes. La derecha del usuario
/// queda a la izquierda de la pantalla (x negativa).
@MainActor
final class MouthScene {
    enum Arch { case upper, lower }
    enum Flank { case right, left }

    private enum FaceState { case pending, active, done }

    private struct Tooth {
        let box: SCNBox
        let arch: Arch
        let flank: Flank
        let index: Int          // 0 = incisivo central ... 7 = muela del juicio
        let position: SIMD3<Float>
        let normal: SIMD3<Float> // hacia fuera de la boca
    }

    // MARK: Geometría

    private static let archA: Float = 2.2     // semieje X del frente de la arcada
    private static let archB: Float = 1.8     // semieje Z del frente de la arcada
    private static let widths: [Float] = [0.62, 0.50, 0.58, 0.50, 0.52, 0.75, 0.80, 0.70]
    private static let biteHalfGap: Float = 0.55
    private static let homePosition = SIMD3<Float>(0, 3.2, 11.5)
    private static let homeTarget = SIMD3<Float>(0, 0, 0.2)

    // MARK: Nodos

    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let targetNode = SCNNode()
    private let brushNode = SCNNode()
    private let swingNode = SCNNode()
    private var teeth: [Tooth] = []
    private var lastKey = ""

    init() {
        scene.background.contents = UIColor.clear
        buildCamera()
        buildLights()
        buildTeeth()
        buildTongue()
        buildBrush()
        goHome(animated: false)
    }

    // MARK: API

    /// Actualiza colores, cámara y cepillo. Es barato si nada ha cambiado.
    func update(plan: BrushPlan, index: Int, finished: Bool, showBrush: Bool) {
        let key = plan.areas.map(\.id).joined(separator: ",") + "|\(plan.method.rawValue)|\(index)|\(finished)|\(showBrush)"
        guard key != lastKey else { return }
        lastKey = key

        recolor(plan: plan, index: index, finished: finished)

        guard !finished, plan.areas.indices.contains(index) else {
            brushNode.isHidden = true
            goHome(animated: true)
            return
        }
        focus(on: plan.areas[index], method: plan.method, showBrush: showBrush)
    }

    // MARK: Construcción

    private func buildCamera() {
        let camera = SCNCamera()
        camera.fieldOfView = 38
        camera.zNear = 0.1
        camera.zFar = 100
        cameraNode.camera = camera

        scene.rootNode.addChildNode(targetNode)
        let look = SCNLookAtConstraint(target: targetNode)
        look.isGimbalLockEnabled = true
        cameraNode.constraints = [look]
        scene.rootNode.addChildNode(cameraNode)

        // Luz que acompaña a la cámara: así la zona activa siempre se ve bien iluminada.
        let headlight = SCNLight()
        headlight.type = .omni
        headlight.intensity = 800
        let headlightNode = SCNNode()
        headlightNode.light = headlight
        headlightNode.position = SCNVector3(0, 1.5, 0)
        cameraNode.addChildNode(headlightNode)
    }

    private func buildLights() {
        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 550
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)
    }

    private static func enamel() -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = UIColor(white: 0.96, alpha: 1)
        m.specular.contents = UIColor(white: 0.9, alpha: 1)
        m.shininess = 0.35
        return m
    }

    private static func tissue(_ color: UIColor) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .blinn
        m.diffuse.contents = color
        m.specular.contents = UIColor(white: 0.5, alpha: 1)
        m.shininess = 0.2
        return m
    }

    /// Punto de la arcada a una distancia `s` (a lo largo de la curva) desde el incisivo central.
    /// Devuelve posición (x, z) y normal exterior (x, z).
    private static func archPoint(
        s: Float, flank: Flank, table: [(phi: Float, s: Float)]
    ) -> (pos: SIMD2<Float>, normal: SIMD2<Float>) {
        let sx: Float = flank == .right ? -1 : 1
        let quarter = table[table.count - 1].s
        if s <= quarter {
            var lo = 0
            while lo + 2 < table.count && table[lo + 1].s < s { lo += 1 }
            let a = table[lo], b = table[lo + 1]
            let t: Float = (b.s - a.s) > 0 ? (s - a.s) / (b.s - a.s) : 0
            let phi = a.phi + (b.phi - a.phi) * t
            let pos = SIMD2<Float>(sx * archA * sin(phi), archB * cos(phi))
            let n = simd_normalize(SIMD2<Float>(sx * sin(phi) / archA, cos(phi) / archB))
            return (pos, n)
        }
        // Tramo recto hacia el fondo de la boca.
        return (SIMD2<Float>(sx * archA, -(s - quarter)), SIMD2<Float>(sx, 0))
    }

    private func buildTeeth() {
        // Tabla longitud-de-arco → ángulo para el frente elíptico.
        var table: [(phi: Float, s: Float)] = [(0, 0)]
        var length: Float = 0
        var previous = SIMD2<Float>(0, Self.archB)
        let steps = 400
        for i in 1...steps {
            let phi = Float(i) / Float(steps) * (.pi / 2)
            let p = SIMD2<Float>(Self.archA * sin(phi), Self.archB * cos(phi))
            length += simd_length(p - previous)
            previous = p
            table.append((phi, length))
        }

        let gumColor = UIColor(red: 0.93, green: 0.47, blue: 0.52, alpha: 1)

        for arch in [Arch.upper, Arch.lower] {
            for flank in [Flank.right, Flank.left] {
                var cursor: Float = 0
                for (i, w) in Self.widths.enumerated() {
                    let center = cursor + w / 2
                    cursor += w + 0.02

                    let (p, n) = Self.archPoint(s: center, flank: flank, table: table)
                    let height: Float = i < 3 ? 1.0 : 0.85
                    let depth: Float = i < 3 ? 0.42 : (i < 5 ? 0.55 : 0.8)

                    let box = SCNBox(width: CGFloat(w - 0.04), height: CGFloat(height),
                                     length: CGFloat(depth), chamferRadius: 0.08)
                    box.materials = (0..<6).map { _ in Self.enamel() }

                    let node = SCNNode(geometry: box)
                    let y = Self.biteHalfGap + height / 2
                    let position = SIMD3<Float>(p.x, arch == .upper ? y : -y, p.y)
                    node.simdPosition = position
                    // Gira el diente para que su cara frontal (+Z local) mire hacia fuera.
                    node.eulerAngles.y = atan2(n.x, n.y)

                    // Encía: un bloque rosa pegado a la raíz del diente.
                    let gumBox = SCNBox(width: CGFloat(w), height: 0.55,
                                        length: CGFloat(depth + 0.25), chamferRadius: 0.15)
                    gumBox.firstMaterial = Self.tissue(gumColor)
                    let gum = SCNNode(geometry: gumBox)
                    let gumY = (height / 2 + 0.2) * (arch == .upper ? 1 : -1)
                    gum.position = SCNVector3(0, gumY, 0)
                    node.addChildNode(gum)

                    scene.rootNode.addChildNode(node)
                    teeth.append(Tooth(box: box, arch: arch, flank: flank, index: i,
                                       position: position, normal: SIMD3<Float>(n.x, 0, n.y)))
                }
            }
        }
    }

    private func buildTongue() {
        let sphere = SCNSphere(radius: 1)
        sphere.segmentCount = 48
        sphere.firstMaterial = Self.tissue(UIColor(red: 0.88, green: 0.38, blue: 0.44, alpha: 1))
        let tongue = SCNNode(geometry: sphere)
        tongue.scale = SCNVector3(1.45, 0.45, 1.3)
        tongue.position = SCNVector3(0, -1.0, -0.1)
        scene.rootNode.addChildNode(tongue)
    }

    private func buildBrush() {
        let handleMaterial = Self.tissue(UIColor(red: 0.12, green: 0.55, blue: 0.85, alpha: 1))
        let bristleMaterial = Self.tissue(UIColor(red: 0.95, green: 0.95, blue: 1.0, alpha: 1))

        let headBox = SCNBox(width: 0.9, height: 0.14, length: 0.26, chamferRadius: 0.05)
        headBox.firstMaterial = handleMaterial
        let head = SCNNode(geometry: headBox)

        // Las cerdas apuntan hacia -Z local, que es la dirección hacia los dientes.
        let bristleBox = SCNBox(width: 0.85, height: 0.18, length: 0.22, chamferRadius: 0.02)
        bristleBox.firstMaterial = bristleMaterial
        let bristles = SCNNode(geometry: bristleBox)
        bristles.position = SCNVector3(0, 0, -0.2)

        let handleCylinder = SCNCylinder(radius: 0.07, height: 2.0)
        handleCylinder.firstMaterial = handleMaterial
        let handle = SCNNode(geometry: handleCylinder)
        handle.eulerAngles.x = .pi / 2
        handle.position = SCNVector3(0, 0, 1.1)

        swingNode.addChildNode(head)
        swingNode.addChildNode(bristles)
        swingNode.addChildNode(handle)
        brushNode.addChildNode(swingNode)
        brushNode.isHidden = true
        scene.rootNode.addChildNode(brushNode)

        // Vaivén a lo largo de la arcada (el eje X local queda tangente a la arcada).
        func sweep(_ dx: CGFloat, _ duration: TimeInterval) -> SCNAction {
            let a = SCNAction.moveBy(x: dx, y: 0, z: 0, duration: duration)
            a.timingMode = .easeInEaseOut
            return a
        }
        swingNode.runAction(.repeatForever(.sequence([sweep(0.35, 0.22), sweep(-0.7, 0.44), sweep(0.35, 0.22)])))
    }

    // MARK: Estado visual

    private static func region(for tooth: Tooth, method: BrushMethod) -> Region {
        if method == .frontAndMolars && tooth.index < 3 {
            return tooth.arch == .upper ? .frontUpper : .frontLower
        }
        switch (tooth.arch, tooth.flank) {
        case (.upper, .right): return .upperRight
        case (.upper, .left): return .upperLeft
        case (.lower, .left): return .lowerLeft
        case (.lower, .right): return .lowerRight
        }
    }

    private func recolor(plan: BrushPlan, index: Int, finished: Bool) {
        var states: [String: FaceState] = [:]
        for (i, area) in plan.areas.enumerated() {
            states[area.id] = (finished || i < index) ? .done : (i == index ? .active : .pending)
        }

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.35
        for tooth in teeth {
            let region = Self.region(for: tooth, method: plan.method)
            let outside = states[region.rawValue + "." + Side.outside.rawValue] ?? .pending
            let inside = states[region.rawValue + "." + Side.inside.rawValue] ?? .pending
            // Orden de materiales de SCNBox: frente, derecha, fondo, izquierda, arriba, abajo.
            Self.paint(tooth.box.materials[0], outside)
            Self.paint(tooth.box.materials[2], inside)
        }
        SCNTransaction.commit()
    }

    private static func paint(_ material: SCNMaterial, _ state: FaceState) {
        switch state {
        case .pending:
            material.diffuse.contents = UIColor(white: 0.96, alpha: 1)
            material.emission.contents = UIColor.black
        case .active:
            material.diffuse.contents = UIColor(red: 0.10, green: 0.62, blue: 0.95, alpha: 1)
            material.emission.contents = UIColor(red: 0.05, green: 0.30, blue: 0.70, alpha: 1)
        case .done:
            material.diffuse.contents = UIColor(red: 0.55, green: 0.86, blue: 0.62, alpha: 1)
            material.emission.contents = UIColor.black
        }
    }

    // MARK: Cámara y cepillo

    private func goHome(animated: Bool) {
        SCNTransaction.begin()
        SCNTransaction.animationDuration = animated ? 0.8 : 0
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        cameraNode.simdPosition = Self.homePosition
        targetNode.simdPosition = Self.homeTarget
        SCNTransaction.commit()
    }

    private func focus(on area: BrushArea, method: BrushMethod, showBrush: Bool) {
        let regionTeeth = teeth.filter { Self.region(for: $0, method: method) == area.region }
        guard !regionTeeth.isEmpty else { return }

        let center = regionTeeth.reduce(SIMD3<Float>(repeating: 0)) { $0 + $1.position } / Float(regionTeeth.count)
        guard let mid = regionTeeth.min(by: {
            simd_distance_squared($0.position, center) < simd_distance_squared($1.position, center)
        }) else { return }

        let upper = mid.arch == .upper
        let n = mid.normal
        let outside = area.side == .outside

        // Cara exterior: cámara fuera, a la altura de los dientes.
        // Cara interior: cámara en el lado opuesto, cruzando el hueco entre las dos arcadas.
        let camera: SIMD3<Float>
        if outside {
            camera = SIMD3<Float>(center.x + n.x * 6.5, center.y * 0.5, center.z + n.z * 6.5)
        } else {
            camera = SIMD3<Float>(center.x - n.x * 7.0, upper ? -0.4 : 0.4, center.z - n.z * 7.0)
        }

        SCNTransaction.begin()
        SCNTransaction.animationDuration = 0.7
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        cameraNode.simdPosition = camera
        targetNode.simdPosition = center
        SCNTransaction.commit()

        // El cepillo aparece junto al diente central de la zona, con las cerdas hacia él.
        brushNode.isHidden = !showBrush
        guard showBrush else { return }
        let offset = n * (outside ? 0.65 : -0.65)
        SCNTransaction.begin()
        SCNTransaction.disableActions = true
        brushNode.simdPosition = mid.position + offset
        brushNode.simdLook(at: mid.position, up: SIMD3<Float>(0, 1, 0), localFront: SIMD3<Float>(0, 0, -1))
        brushNode.opacity = 0
        SCNTransaction.commit()
        brushNode.runAction(.fadeIn(duration: 0.4))
    }
}
