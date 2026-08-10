import AppKit
import SceneKit
import SwiftUI

enum PageArtworkKind: String, CaseIterable {
    case home
    case protect
    case analyze
    case voice
    case privacy
    case settings
}

/// A cinematic page introduction built around one tactile object. The object
/// is generated in code, works offline, and responds to pointer drag without
/// becoming part of the task flow.
struct PageHero<Actions: View>: View {
    let title: String
    let detail: String
    let artwork: PageArtworkKind
    let eyebrow: String?
    let actions: Actions

    init(
        _ title: String,
        detail: String,
        artwork: PageArtworkKind,
        eyebrow: String? = nil,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.detail = detail
        self.artwork = artwork
        self.eyebrow = eyebrow
        self.actions = actions()
    }

    var body: some View {
        ZStack {
            LinearGradient(
                colors: artwork.heroColors,
                startPoint: artwork.gradientStart,
                endPoint: artwork.gradientEnd
            )

            Circle()
                .fill(artwork.glowColor.opacity(0.44))
                .frame(width: 320, height: 320)
                .blur(radius: 58)
                .offset(x: -165, y: -34)

            Circle()
                .fill(Color.white.opacity(0.10))
                .frame(width: 210, height: 210)
                .blur(radius: 44)
                .offset(x: 250, y: 142)

            HStack(spacing: 16) {
                InteractivePageArtwork(kind: artwork)
                    .frame(minWidth: 330, maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 15) {
                    if let eyebrow {
                        Text(eyebrow.uppercased())
                            .font(.caption2.weight(.bold))
                            .tracking(1.1)
                            .foregroundStyle(.white.opacity(0.68))
                    }

                    Text(title)
                        .font(.system(size: 40, weight: .medium))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Text(detail)
                        .font(.title3.weight(.regular))
                        .foregroundStyle(.white.opacity(0.74))
                        .fixedSize(horizontal: false, vertical: true)

                    actions
                        .padding(.top, 6)
                }
                .frame(minWidth: 230, maxWidth: 305, alignment: .leading)
                .padding(.trailing, 34)
            }
            .padding(.leading, 10)
        }
        .frame(height: 350)
        .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(Color.white.opacity(0.14), lineWidth: 0.7)
        }
        .shadow(color: artwork.shadowColor.opacity(0.20), radius: 24, y: 12)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("pageHero-\(artwork.rawValue)")
    }
}

extension PageHero where Actions == EmptyView {
    init(_ title: String, detail: String, artwork: PageArtworkKind, eyebrow: String? = nil) {
        self.init(title, detail: detail, artwork: artwork, eyebrow: eyebrow) {
            EmptyView()
        }
    }
}

struct InteractivePageArtwork: View {
    let kind: PageArtworkKind
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        SceneArtworkRepresentable(kind: kind, reduceMotion: reduceMotion)
            .contentShape(Rectangle())
            .help(Text(verbatim: "Drag to move the object"))
    }
}

private extension PageArtworkKind {
    var heroColors: [Color] {
        switch self {
        case .home:
            [Color(red: 0.035, green: 0.10, blue: 0.25), Color(red: 0.03, green: 0.39, blue: 0.48)]
        case .protect:
            [Color(red: 0.035, green: 0.09, blue: 0.28), Color(red: 0.10, green: 0.28, blue: 0.72)]
        case .analyze:
            [Color(red: 0.20, green: 0.07, blue: 0.25), Color(red: 0.70, green: 0.28, blue: 0.08)]
        case .voice:
            [Color(red: 0.08, green: 0.06, blue: 0.27), Color(red: 0.36, green: 0.12, blue: 0.61)]
        case .privacy:
            [Color(red: 0.02, green: 0.16, blue: 0.21), Color(red: 0.02, green: 0.45, blue: 0.39)]
        case .settings:
            [Color(red: 0.08, green: 0.12, blue: 0.24), Color(red: 0.35, green: 0.31, blue: 0.60)]
        }
    }

    var glowColor: Color {
        switch self {
        case .home: Color(red: 0.10, green: 0.92, blue: 0.74)
        case .protect: Color(red: 0.20, green: 0.72, blue: 1.0)
        case .analyze: Color(red: 1.0, green: 0.52, blue: 0.14)
        case .voice: Color(red: 0.66, green: 0.24, blue: 1.0)
        case .privacy: Color(red: 0.10, green: 0.92, blue: 0.72)
        case .settings: Color(red: 0.44, green: 0.68, blue: 1.0)
        }
    }

    var shadowColor: Color { heroColors.last ?? .black }

    var gradientStart: UnitPoint {
        switch self {
        case .analyze, .settings: .topLeading
        default: .bottomLeading
        }
    }

    var gradientEnd: UnitPoint {
        switch self {
        case .analyze, .settings: .bottomTrailing
        default: .topTrailing
        }
    }
}

private struct SceneArtworkRepresentable: NSViewRepresentable {
    let kind: PageArtworkKind
    let reduceMotion: Bool

    func makeNSView(context: Context) -> InteractiveSceneView {
        let view = InteractiveSceneView(frame: .zero)
        configure(view)
        return view
    }

    func updateNSView(_ view: InteractiveSceneView, context: Context) {
        guard view.artworkKind != kind || view.reduceMotion != reduceMotion else { return }
        configure(view)
    }

    private func configure(_ view: InteractiveSceneView) {
        view.artworkKind = kind
        view.reduceMotion = reduceMotion
        view.scene = PageArtworkSceneFactory.makeScene(for: kind, reduceMotion: reduceMotion)
        view.artworkRoot = view.scene?.rootNode.childNode(withName: "artwork-root", recursively: true)
        view.backgroundColor = .clear
        view.allowsCameraControl = false
        view.autoenablesDefaultLighting = false
        view.antialiasingMode = .multisampling4X
        view.preferredFramesPerSecond = reduceMotion ? 20 : 60
        view.rendersContinuously = !reduceMotion
        view.isPlaying = !reduceMotion
    }
}

private final class InteractiveSceneView: SCNView {
    var artworkKind: PageArtworkKind?
    var reduceMotion = false
    weak var artworkRoot: SCNNode?
    private var dragStart = SCNVector3Zero
    private var dragOrigin = NSPoint.zero

    override func resetCursorRects() {
        addCursorRect(bounds, cursor: .openHand)
    }

    override func mouseDown(with event: NSEvent) {
        dragStart = artworkRoot?.eulerAngles ?? SCNVector3Zero
        dragOrigin = convert(event.locationInWindow, from: nil)
        NSCursor.closedHand.set()
    }

    override func mouseDragged(with event: NSEvent) {
        guard let artworkRoot else { return }
        let location = convert(event.locationInWindow, from: nil)
        let normalizedX = (location.x - dragOrigin.x) / max(bounds.width, 1)
        let normalizedY = (location.y - dragOrigin.y) / max(bounds.height, 1)
        let proposedX = dragStart.x - normalizedY * 2.2
        let clampedX = max(CGFloat(-0.55), min(CGFloat(0.35), proposedX))
        artworkRoot.eulerAngles.x = clampedX
        artworkRoot.eulerAngles.y = dragStart.y + normalizedX * 3.0
        artworkRoot.eulerAngles.z = dragStart.z
        needsDisplay = true
    }

    override func mouseUp(with event: NSEvent) {
        NSCursor.openHand.set()
        guard let artworkRoot else { return }
        SCNTransaction.begin()
        SCNTransaction.animationDuration = reduceMotion ? 0 : 0.55
        SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .easeOut)
        artworkRoot.eulerAngles = PageArtworkSceneFactory.restingAngle
        SCNTransaction.commit()
        needsDisplay = true
    }
}

enum PageArtworkSceneFactory {
    static let restingAngle = SCNVector3(-0.10, 0.18, 0)

    static func makeScene(for kind: PageArtworkKind, reduceMotion: Bool) -> SCNScene {
        let scene = SCNScene()
        scene.background.contents = NSColor.clear

        let root = SCNNode()
        root.name = "artwork-root"
        root.eulerAngles = restingAngle
        scene.rootNode.addChildNode(root)

        let motion = SCNNode()
        motion.name = "artwork-\(kind.rawValue)"
        root.addChildNode(motion)

        switch kind {
        case .home: buildHome(in: motion)
        case .protect: buildProtection(in: motion)
        case .analyze: buildAnalysis(in: motion)
        case .voice: buildVoice(in: motion, reduceMotion: reduceMotion)
        case .privacy: buildPrivacy(in: motion)
        case .settings: buildSettings(in: motion, reduceMotion: reduceMotion)
        }

        if !reduceMotion {
            let rise = SCNAction.moveBy(x: 0, y: 0.10, z: 0, duration: 1.9)
            rise.timingMode = .easeInEaseOut
            motion.runAction(.repeatForever(.sequence([rise, rise.reversed()])), forKey: "idle-float")
        }

        addCameraAndLighting(to: scene)
        addShadowPlane(to: scene)
        return scene
    }

    private static func buildHome(in root: SCNNode) {
        let blue = material(color: color(0.20, 0.34, 0.78), metalness: 0.35, roughness: 0.22)
        let teal = material(color: color(0.13, 0.53, 0.42), metalness: 0.28, roughness: 0.24)
        let pale = material(color: color(0.72, 0.84, 0.90), metalness: 0.12, roughness: 0.28, alpha: 0.82)

        let core = SCNNode(geometry: SCNSphere(radius: 0.56))
        core.geometry?.materials = [blue]
        root.addChildNode(core)

        let inner = torus(radius: 0.92, thickness: 0.055, material: teal)
        inner.eulerAngles = SCNVector3(Float.pi / 2, 0.20, 0.18)
        root.addChildNode(inner)

        let outer = torus(radius: 1.30, thickness: 0.035, material: pale)
        outer.eulerAngles = SCNVector3(Float.pi / 2.5, -0.35, 0.42)
        root.addChildNode(outer)

        [SCNVector3(-1.10, 0.42, 0.28), SCNVector3(1.18, -0.16, 0.18), SCNVector3(0.18, 1.18, -0.20)].enumerated().forEach { index, position in
            let satellite = SCNNode(geometry: SCNSphere(radius: index == 1 ? 0.13 : 0.10))
            satellite.geometry?.materials = [index == 1 ? teal : pale]
            satellite.position = position
            root.addChildNode(satellite)
        }
    }

    private static func buildProtection(in root: SCNNode) {
        let blue = material(color: color(0.19, 0.37, 0.82), metalness: 0.40, roughness: 0.20)
        let cyan = material(color: color(0.23, 0.68, 0.75), metalness: 0.22, roughness: 0.22)
        let glass = material(color: color(0.65, 0.80, 0.96), metalness: 0.05, roughness: 0.18, alpha: 0.40)

        let shield = SCNNode(geometry: shieldGeometry(material: blue))
        shield.scale = SCNVector3(0.92, 0.92, 0.92)
        shield.position = SCNVector3(0, -0.10, 0)
        root.addChildNode(shield)

        let halo = torus(radius: 1.28, thickness: 0.045, material: cyan)
        halo.eulerAngles = SCNVector3(Float.pi / 2, 0.18, 0)
        root.addChildNode(halo)

        for x in [-1.45, 1.45] {
            let panel = SCNBox(width: 0.46, height: 0.82, length: 0.08, chamferRadius: 0.09)
            panel.materials = [glass]
            let node = SCNNode(geometry: panel)
            node.position = SCNVector3(Float(x), x < 0 ? 0.32 : -0.24, -0.12)
            node.eulerAngles.y = x < 0 ? 0.32 : -0.32
            root.addChildNode(node)
        }
    }

    private static func buildAnalysis(in root: SCNNode) {
        let amber = material(color: color(0.83, 0.48, 0.10), metalness: 0.30, roughness: 0.20)
        let blue = material(color: color(0.25, 0.40, 0.80), metalness: 0.28, roughness: 0.24)
        let slate = material(color: color(0.75, 0.79, 0.85), metalness: 0.08, roughness: 0.32, alpha: 0.64)

        let document = SCNBox(width: 2.05, height: 1.38, length: 0.10, chamferRadius: 0.18)
        document.materials = [slate]
        let documentNode = SCNNode(geometry: document)
        documentNode.position = SCNVector3(-0.28, 0.02, -0.38)
        root.addChildNode(documentNode)

        for y in [-0.34, 0.04, 0.42] {
            let line = SCNBox(width: y == 0.42 ? 1.0 : 1.35, height: 0.055, length: 0.025, chamferRadius: 0.02)
            line.materials = [blue]
            let lineNode = SCNNode(geometry: line)
            lineNode.position = SCNVector3(-0.38, Float(y), -0.29)
            root.addChildNode(lineNode)
        }

        let lens = torus(radius: 0.72, thickness: 0.105, material: amber)
        lens.position = SCNVector3(0.34, 0.30, 0.18)
        lens.eulerAngles.x = .pi / 2
        root.addChildNode(lens)

        let handle = SCNCapsule(capRadius: 0.105, height: 1.05)
        handle.materials = [amber]
        let handleNode = SCNNode(geometry: handle)
        handleNode.position = SCNVector3(1.02, -0.48, 0.16)
        handleNode.eulerAngles.z = -0.72
        root.addChildNode(handleNode)
    }

    private static func buildVoice(in root: SCNNode, reduceMotion: Bool) {
        let violet = material(color: color(0.36, 0.30, 0.73), metalness: 0.32, roughness: 0.20)
        let blue = material(color: color(0.20, 0.45, 0.82), metalness: 0.26, roughness: 0.22)
        let mist = material(color: color(0.69, 0.77, 0.92), metalness: 0.08, roughness: 0.30, alpha: 0.78)
        let heights: [CGFloat] = [0.56, 1.04, 1.58, 2.10, 1.58, 1.04, 0.56]

        for (index, height) in heights.enumerated() {
            let geometry = SCNCapsule(capRadius: 0.105, height: height)
            geometry.materials = [index == 3 ? violet : (index.isMultiple(of: 2) ? blue : mist)]
            let bar = SCNNode(geometry: geometry)
            bar.name = "voice-bar-\(index)"
            bar.position = SCNVector3(Float(index - 3) * 0.40, 0, Float(abs(index - 3)) * -0.05)
            root.addChildNode(bar)

            if !reduceMotion {
                let scale = SCNAction.scale(to: index == 3 ? 1.09 : 1.04, duration: 0.72 + Double(index) * 0.035)
                scale.timingMode = .easeInEaseOut
                bar.runAction(.repeatForever(.sequence([scale, scale.reversed()])), forKey: "voice-pulse")
            }
        }

        let ring = torus(radius: 1.62, thickness: 0.035, material: mist)
        ring.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
        ring.position.z = -0.42
        root.addChildNode(ring)
    }

    private static func buildPrivacy(in root: SCNNode) {
        let teal = material(color: color(0.14, 0.47, 0.51), metalness: 0.38, roughness: 0.20)
        let pale = material(color: color(0.64, 0.82, 0.82), metalness: 0.14, roughness: 0.24)
        let dark = material(color: color(0.12, 0.17, 0.23), metalness: 0.50, roughness: 0.20)

        let shackle = torus(radius: 0.68, thickness: 0.13, material: pale)
        shackle.eulerAngles.x = .pi / 2
        shackle.position = SCNVector3(0, 0.62, -0.04)
        root.addChildNode(shackle)

        let body = SCNBox(width: 1.78, height: 1.30, length: 0.52, chamferRadius: 0.24)
        body.materials = [teal]
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position = SCNVector3(0, -0.35, 0.12)
        root.addChildNode(bodyNode)

        let keyTop = SCNNode(geometry: SCNSphere(radius: 0.14))
        keyTop.geometry?.materials = [dark]
        keyTop.position = SCNVector3(0, -0.20, 0.43)
        root.addChildNode(keyTop)

        let keyStem = SCNCapsule(capRadius: 0.055, height: 0.42)
        keyStem.materials = [dark]
        let keyStemNode = SCNNode(geometry: keyStem)
        keyStemNode.position = SCNVector3(0, -0.48, 0.43)
        root.addChildNode(keyStemNode)

        let orbit = torus(radius: 1.40, thickness: 0.035, material: pale)
        orbit.eulerAngles = SCNVector3(Float.pi / 2.5, 0.40, 0.20)
        root.addChildNode(orbit)
    }

    private static func buildSettings(in root: SCNNode, reduceMotion: Bool) {
        let slabMaterial = material(color: color(0.72, 0.76, 0.83), metalness: 0.20, roughness: 0.26)
        let knobMaterials = [
            material(color: color(0.22, 0.38, 0.78), metalness: 0.34, roughness: 0.20),
            material(color: color(0.20, 0.55, 0.48), metalness: 0.30, roughness: 0.22),
            material(color: color(0.72, 0.43, 0.13), metalness: 0.30, roughness: 0.22),
        ]

        let slab = SCNBox(width: 2.90, height: 1.62, length: 0.20, chamferRadius: 0.22)
        slab.materials = [slabMaterial]
        let slabNode = SCNNode(geometry: slab)
        slabNode.position.z = -0.25
        root.addChildNode(slabNode)

        let positions: [SCNVector3] = [
            SCNVector3(-0.88, 0.26, 0),
            SCNVector3(0, -0.28, 0),
            SCNVector3(0.88, 0.26, 0),
        ]

        for index in positions.indices {
            let dial = SCNNode()
            dial.name = "settings-dial-\(index)"
            dial.position = positions[index]

            let cylinder = SCNCylinder(radius: 0.38, height: 0.24)
            cylinder.radialSegmentCount = 48
            cylinder.materials = [knobMaterials[index]]
            let knob = SCNNode(geometry: cylinder)
            knob.eulerAngles.x = .pi / 2
            dial.addChildNode(knob)

            let markGeometry = SCNBox(width: 0.055, height: 0.25, length: 0.055, chamferRadius: 0.02)
            markGeometry.materials = [material(color: .white, metalness: 0.05, roughness: 0.30)]
            let mark = SCNNode(geometry: markGeometry)
            mark.position = SCNVector3(0, 0.18, 0.15)
            dial.addChildNode(mark)
            root.addChildNode(dial)

            if !reduceMotion {
                let turn = SCNAction.rotateBy(x: 0, y: 0, z: index == 1 ? -0.18 : 0.13, duration: 1.7 + Double(index) * 0.2)
                turn.timingMode = .easeInEaseOut
                dial.runAction(.repeatForever(.sequence([turn, turn.reversed()])), forKey: "dial-turn")
            }
        }
    }

    private static func shieldGeometry(material: SCNMaterial) -> SCNGeometry {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 0, y: 1.10))
        path.line(to: NSPoint(x: 0.92, y: 0.72))
        path.line(to: NSPoint(x: 0.78, y: -0.42))
        path.curve(
            to: NSPoint(x: 0, y: -1.18),
            controlPoint1: NSPoint(x: 0.66, y: -0.84),
            controlPoint2: NSPoint(x: 0.26, y: -1.08)
        )
        path.curve(
            to: NSPoint(x: -0.78, y: -0.42),
            controlPoint1: NSPoint(x: -0.26, y: -1.08),
            controlPoint2: NSPoint(x: -0.66, y: -0.84)
        )
        path.line(to: NSPoint(x: -0.92, y: 0.72))
        path.close()

        let shape = SCNShape(path: path, extrusionDepth: 0.28)
        shape.chamferRadius = 0.08
        shape.chamferMode = .both
        shape.materials = [material]
        return shape
    }

    private static func torus(radius: CGFloat, thickness: CGFloat, material: SCNMaterial) -> SCNNode {
        let geometry = SCNTorus(ringRadius: radius, pipeRadius: thickness)
        geometry.ringSegmentCount = 72
        geometry.pipeSegmentCount = 18
        geometry.materials = [material]
        return SCNNode(geometry: geometry)
    }

    private static func material(
        color: NSColor,
        metalness: CGFloat,
        roughness: CGFloat,
        alpha: CGFloat = 1
    ) -> SCNMaterial {
        let material = SCNMaterial()
        material.lightingModel = .physicallyBased
        material.diffuse.contents = color.withAlphaComponent(alpha)
        material.metalness.contents = metalness
        material.roughness.contents = roughness
        material.transparency = alpha
        material.isDoubleSided = true
        return material
    }

    private static func color(_ red: CGFloat, _ green: CGFloat, _ blue: CGFloat) -> NSColor {
        NSColor(calibratedRed: red, green: green, blue: blue, alpha: 1)
    }

    private static func addCameraAndLighting(to scene: SCNScene) {
        let camera = SCNCamera()
        camera.fieldOfView = 27
        camera.zNear = 0.1
        camera.zFar = 100
        let cameraNode = SCNNode()
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, 0.12, 7.4)
        scene.rootNode.addChildNode(cameraNode)

        let key = SCNLight()
        key.type = .omni
        key.intensity = 920
        key.color = NSColor.white
        key.castsShadow = true
        key.shadowRadius = 9
        key.shadowSampleCount = 12
        let keyNode = SCNNode()
        keyNode.light = key
        keyNode.position = SCNVector3(-3.8, 4.6, 6.0)
        scene.rootNode.addChildNode(keyNode)

        let fill = SCNLight()
        fill.type = .omni
        fill.intensity = 520
        fill.color = color(0.58, 0.68, 0.95)
        let fillNode = SCNNode()
        fillNode.light = fill
        fillNode.position = SCNVector3(4.0, 1.4, 4.0)
        scene.rootNode.addChildNode(fillNode)

        let ambient = SCNLight()
        ambient.type = .ambient
        ambient.intensity = 260
        ambient.color = NSColor(calibratedWhite: 0.78, alpha: 1)
        let ambientNode = SCNNode()
        ambientNode.light = ambient
        scene.rootNode.addChildNode(ambientNode)
    }

    private static func addShadowPlane(to scene: SCNScene) {
        let floor = SCNPlane(width: 5.4, height: 3.4)
        let floorMaterial = SCNMaterial()
        floorMaterial.diffuse.contents = NSColor(calibratedWhite: 0.10, alpha: 0.035)
        floorMaterial.transparency = 0.18
        floor.materials = [floorMaterial]
        let floorNode = SCNNode(geometry: floor)
        floorNode.eulerAngles.x = -.pi / 2
        floorNode.position = SCNVector3(0, -1.55, 0)
        scene.rootNode.addChildNode(floorNode)
    }
}
