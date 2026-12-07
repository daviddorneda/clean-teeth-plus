import SceneKit
import SwiftUI

/// Puente SwiftUI ⇄ SceneKit para la boca 3D.
struct MouthSceneView: UIViewRepresentable {
    let plan: BrushPlan
    let index: Int
    let finished: Bool
    var showBrush: Bool = true

    @MainActor
    final class Coordinator {
        let mouth = MouthScene()
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = context.coordinator.mouth.scene
        view.pointOfView = context.coordinator.mouth.cameraNode
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.autoenablesDefaultLighting = false
        view.allowsCameraControl = false
        view.rendersContinuously = true
        view.isUserInteractionEnabled = false
        view.accessibilityElementsHidden = true
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.mouth.update(plan: plan, index: index,
                                         finished: finished, showBrush: showBrush)
    }
}
