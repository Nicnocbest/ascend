import SceneKit
import SwiftUI

/// Die Büste mit den AirPods. Sieben Knochen von der Brust bis zum Kopf, damit sie sich biegt statt zu knicken.
/// Sitzt du gerade, steht das erste Licht hinter ihr. Wirst du krumm, geht es aus.
@MainActor
final class BustStage {
    enum Look: Equatable { case idle, good, bent, warned }

    /// Wo der Zeiger auf dem Maßband steht
    @Observable
    final class Needle { var angle = 0.0 }

    /// Ausschnitt: so hoch ist das Bild in der Szene, und dahin schaut die Kamera
    static let high = 4.85, lookX = 0.6, lookY = 0.7

    let scene = SCNScene()
    let camera = SCNNode()
    let needle = Needle()
    private var bones: [SCNNode] = []
    private let key = SCNLight(), air = SCNLight(), rim = SCNLight(), edge = SCNLight()

    init() {
        let c = SCNCamera()
        c.fieldOfView = 20
        c.projectionDirection = .vertical
        c.zNear = 1
        c.zFar = 40
        camera.camera = c
        camera.position = SCNVector3(Self.lookX, Self.lookY, Self.high / 2 / tan(10 * .pi / 180))
        scene.rootNode.addChildNode(camera)
        build()
        place(key, 3, 4, 5)
        place(rim, -4, 2.2, -4)
        place(edge, 5, 1, -4)
        air.type = .ambient
        let n = SCNNode()
        n.light = air
        scene.rootNode.addChildNode(n)
        light(.idle, 0)
    }

    // MARK: Aufbauen

    /// Bust.bin: Gelenke, dann Punkte, Normalen, Gewichte, Knochennummern und Schatten, zuletzt die Dreiecke
    private func build() {
        guard let u = Bundle.main.url(forResource: "Bust", withExtension: "bin"), let d = try? Data(contentsOf: u), d.count > 16 else { return }
        func int(_ at: Int) -> Int { Int(d.withUnsafeBytes { $0.loadUnaligned(fromByteOffset: at, as: UInt32.self) }) }
        let n = int(4), faces = int(8), count = int(12)
        guard count == 7, d.count >= 16 + count * 12 + n * 45 + faces * 12 else { return }
        var at = 16
        func part(_ size: Int) -> Data {
            defer { at += size }
            return d.subdata(in: at..<at + size)
        }
        let joints = part(count * 12).withUnsafeBytes { r in
            (0..<count).map { k in
                SCNVector3(r.loadUnaligned(fromByteOffset: k * 12, as: Float.self), r.loadUnaligned(fromByteOffset: k * 12 + 4, as: Float.self), r.loadUnaligned(fromByteOffset: k * 12 + 8, as: Float.self))
            }
        }
        func source(_ x: Data, _ s: SCNGeometrySource.Semantic, _ parts: Int, float: Bool = true) -> SCNGeometrySource {
            let size = float ? 4 : 1
            return SCNGeometrySource(data: x, semantic: s, vectorCount: n, usesFloatComponents: float, componentsPerVector: parts, bytesPerComponent: size, dataOffset: 0, dataStride: parts * size)
        }
        let points = source(part(n * 12), .vertex, 3), normals = source(part(n * 12), .normal, 3)
        let weights = source(part(n * 16), .boneWeights, 4), numbers = source(part(n * 4), .boneIndices, 4, float: false)
        let shade = part(n).flatMap { v -> [Float] in
            let a = pow(Float(v) / 255, 1.25)
            return [a, a, a, 1]
        }
        at += (4 - n % 4) % 4
        let colors = source(shade.withUnsafeBytes { Data($0) }, .color, 4)
        let element = SCNGeometryElement(data: part(faces * 12), primitiveType: .triangles, primitiveCount: faces, bytesPerIndex: 4)
        let body = SCNGeometry(sources: [points, normals, colors], elements: [element])
        body.materials = [Self.matter(UIColor(red: 0.80, green: 0.79, blue: 0.79, alpha: 1), 0.6)]

        for (k, p) in joints.enumerated() {
            let node = SCNNode(), before = k == 0 ? SCNVector3Zero : joints[k - 1]
            node.position = SCNVector3(p.x - before.x, p.y - before.y, p.z - before.z)
            if k > 0 { bones[k - 1].addChildNode(node) }
            bones.append(node)
        }
        let turn = SCNNode(), skin = SCNNode(geometry: body)
        turn.eulerAngles.y = 58 * .pi / 180
        skin.addChildNode(bones[0])
        let back = joints.map { NSValue(scnMatrix4: SCNMatrix4MakeTranslation(-$0.x, -$0.y, -$0.z)) }
        let skinner = SCNSkinner(baseGeometry: body, bones: bones, boneInverseBindTransforms: back, boneWeights: weights, boneIndices: numbers)
        skinner.skeleton = bones[0]
        skin.skinner = skinner
        turn.addChildNode(skin)
        scene.rootNode.addChildNode(turn)
        bones[count - 1].addChildNode(airPod())
    }

    private static func matter(_ color: UIColor, _ rough: Double) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = color
        m.roughness.contents = rough
        m.metalness.contents = 0.0
        return m
    }

    private func airPod() -> SCNNode {
        let white = Self.matter(.white, 0.25)
        let ball = SCNSphere(radius: 0.1), stem = SCNCapsule(capRadius: 0.042, height: 0.32)
        ball.segmentCount = 40
        ball.materials = [white]
        stem.radialSegmentCount = 28
        stem.materials = [white]
        let a = SCNNode(geometry: ball), b = SCNNode(geometry: stem), out = SCNNode()
        a.scale = SCNVector3(0.62, 1, 1)
        b.position = SCNVector3(-0.055, -0.15, 0.075)
        b.eulerAngles = SCNVector3(-0.35, 0, -0.1)
        out.position = SCNVector3(-0.755, 0.125, 0.05)
        out.addChildNode(a)
        out.addChildNode(b)
        return out
    }

    private func place(_ l: SCNLight, _ x: Float, _ y: Float, _ z: Float) {
        l.type = .directional
        let n = SCNNode()
        n.light = l
        n.position = SCNVector3(x, y, z)
        n.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(n)
    }

    // MARK: Licht

    func light(_ look: Look, _ seconds: Double = 0.6) {
        /// Farbe und Stärke
        func set(_ l: SCNLight, _ color: Color, _ power: CGFloat) {
            l.color = UIColor(color)
            l.intensity = power
        }
        let cold = Color(red: 0.85, green: 0.88, blue: 0.95)
        SCNTransaction.begin()
        SCNTransaction.animationDuration = seconds
        switch look {
        case .idle:
            set(air, Color(white: 0.70), 120)
            set(key, .white, 430)
            set(rim, .white, 1000)
            set(edge, .white, 380)
        case .good:
            set(air, Color(red: 0.72, green: 0.66, blue: 0.64), 110)
            set(key, Color(red: 1, green: 0.97, blue: 0.95), 430)
            set(rim, Ink.glow, 2700)
            set(edge, Ink.gain, 900)
        case .bent:
            set(air, Color(red: 0.66, green: 0.67, blue: 0.72), 90)
            set(key, .white, 330)
            set(rim, cold, 420)
            set(edge, cold, 160)
        case .warned:
            set(air, Color(red: 0.66, green: 0.67, blue: 0.72), 80)
            set(key, .white, 300)
            set(rim, .white, 2900)
            set(edge, .white, 900)
        }
        SCNTransaction.commit()
    }

    // MARK: Haltung

    /// Anteile der Neigung je Knochen, das meiste macht der Hals
    private static let bend: [Float] = [0.06, 0.08, 0.10, 0.26, 0.14, 0.12, 0.24]
    private static let twist: [Float] = [0, 0, 0.05, 0.2, 0.2, 0.2, 0.35]
    static let reach = -15.0...45.0

    /// Grad nach vorn, zur Seite und Blickrichtung
    func pose(_ front: Double, _ side: Double, _ gaze: Double, _ seconds: Double = 0.09) {
        let tip = min(Self.reach.upperBound, max(Self.reach.lowerBound, front))
        if bones.count == 7 {
            let r = Float.pi / 180, v = Float(max(-25, min(45, front))) * r, s = Float(max(-35, min(35, side))) * r, g = Float(max(-60, min(60, gaze))) * r
            SCNTransaction.begin()
            SCNTransaction.animationDuration = seconds
            SCNTransaction.animationTimingFunction = CAMediaTimingFunction(name: .linear)
            for (k, b) in bones.enumerated() {
                let turn = simd_quatf(angle: g * Self.twist[k], axis: [0, 1, 0]), nod = simd_quatf(angle: v * Self.bend[k], axis: [1, 0, 0]), tilt = simd_quatf(angle: s * Self.twist[k], axis: [0, 0, 1])
                b.simdOrientation = turn * nod * tilt
            }
            SCNTransaction.commit()
        }
        withAnimation(.linear(duration: seconds)) { needle.angle = tip }
    }
}

private struct BustModel: UIViewRepresentable {
    let stage: BustStage

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = stage.scene
        v.pointOfView = stage.camera
        v.backgroundColor = .clear
        v.isOpaque = false
        v.antialiasingMode = .multisampling4X
        v.preferredFramesPerSecond = 60
        v.isUserInteractionEnabled = false
        v.isAccessibilityElement = false
        return v
    }

    func updateUIView(_ v: SCNView, context: Context) {}
}

/// Büste, Licht und Maßband zusammen
struct BustView: View {
    let stage: BustStage
    var look: BustStage.Look
    /// Ab hier zählt es als krumm. nil: ohne Maßband
    var limit: Double?

    var body: some View {
        ZStack {
            GeometryReader { g in
                // Größer als das Bild, damit das Licht am Rand ausläuft und keine Kante hat
                let r = min(250, g.size.height * 0.72)
                RadialGradient(stops: [.init(color: Ink.glow.opacity(0.56), location: 0), .init(color: Ink.ember.opacity(0.40), location: 0.28), .init(color: Ink.dusk.opacity(0.24), location: 0.6),
                                       .init(color: Ink.deep.opacity(0.13), location: 0.82), .init(color: Ink.deep.opacity(0), location: 1)],
                               center: .center, startRadius: 0, endRadius: r)
                    .frame(width: 2 * r, height: 2 * r)
                    .position(x: g.size.width * 0.36, y: g.size.height * 0.42)
            }
            .opacity(look == .good ? 1 : 0)
            .animation(.easeInOut(duration: look == .good ? 1.1 : 0.45), value: look)
            BustModel(stage: stage)
                .mask { LinearGradient(stops: [.init(color: .black, location: 0), .init(color: .black, location: 0.66), .init(color: .clear, location: 0.99)], startPoint: .top, endPoint: .bottom) }
            if let limit { TiltLive(needle: stage.needle, limit: limit, look: look) }
        }
        .onChange(of: look, initial: true) { stage.light(look) }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Eigene Ansicht, damit bei jeder Messung nur das Maßband neu gezeichnet wird
private struct TiltLive: View {
    let needle: BustStage.Needle
    var limit: Double
    var look: BustStage.Look

    var body: some View { TiltScale(angle: needle.angle, limit: limit, look: look) }
}

/// Maßband im Bogen um den Kopf: links bist du gerade, hinter dem langen Strich krumm
private struct TiltScale: View, Animatable {
    var angle: Double
    var limit: Double
    var look: BustStage.Look

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    var body: some View {
        Canvas { c, size in
            let unit = size.height / BustStage.high, m = CGPoint(x: size.width / 2 - BustStage.lookX * unit, y: size.height / 2 + BustStage.lookY * unit), r = 2.72 * unit
            func mark(_ a: Double, _ half: Double) -> Path {
                let w = a * .pi / 180, x = sin(w), y = cos(w)
                return Path { p in
                    p.move(to: CGPoint(x: m.x + x * (r - half), y: m.y - y * (r - half)))
                    p.addLine(to: CGPoint(x: m.x + x * (r + half), y: m.y - y * (r + half)))
                }
            }
            let on = look != .idle
            for i in stride(from: BustStage.reach.lowerBound, through: BustStage.reach.upperBound, by: 2.5) where abs(i - limit) > 1.6 {
                let lit = on && (i >= min(0, angle) && i <= max(0, angle))
                c.stroke(mark(i, i == 0 ? 11 : 7), with: .color(.white.opacity(lit ? 1 : 0.26)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            }
            c.stroke(mark(limit, 12), with: .color(.white.opacity(0.62)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
            guard on else { return }
            let ink = look == .good ? Ink.gain : Color.white
            var glow = c
            glow.addFilter(.shadow(color: ink.opacity(0.9), radius: 7))
            glow.stroke(mark(angle, 14), with: .color(ink), style: StrokeStyle(lineWidth: 3.2, lineCap: .round))
        }
    }
}
