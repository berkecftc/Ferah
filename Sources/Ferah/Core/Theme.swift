import SwiftUI
import AppKit
import QuartzCore

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }

    static let ferahMint = Color(hex: 0x3EE6B5)
    static let ferahBase = Color(hex: 0x0A161D)
}

enum Phase: Equatable {
    case idle, scanning, results, working, done
}

enum Module: String, CaseIterable, Identifiable {
    case smartCare, cleanup, protection, performance, applications, clutter, spaceLens, wipe

    var id: String { rawValue }

    var title: String {
        switch self {
        case .smartCare: return "Akıllı Bakım"
        case .cleanup: return "Temizlik"
        case .protection: return "Koruma"
        case .performance: return "Performans"
        case .applications: return "Uygulamalar"
        case .clutter: return "Dosyalarım"
        case .spaceLens: return "Disk Haritası"
        case .wipe: return "Silme Modu"
        }
    }

    var icon: String {
        switch self {
        case .smartCare: return "sparkles"
        case .cleanup: return "wind"
        case .protection: return "checkmark.shield"
        case .performance: return "bolt.horizontal"
        case .applications: return "square.stack.3d.up"
        case .clutter: return "doc.on.doc"
        case .spaceLens: return "square.grid.3x3.square"
        case .wipe: return "hand.wave"
        }
    }

    var tint: Color {
        switch self {
        case .smartCare: return Color(hex: 0x3EE6B5)
        case .cleanup: return Color(hex: 0x5BE38F)
        case .protection: return Color(hex: 0x5CC8FF)
        case .performance: return Color(hex: 0xFFBE4D)
        case .applications: return Color(hex: 0xA48BFF)
        case .clutter: return Color(hex: 0xFF8BA7)
        case .spaceLens: return Color(hex: 0x3FD9E8)
        case .wipe: return Color(hex: 0x9DB8FF)
        }
    }

    var background: [Color] {
        switch self {
        case .smartCare: return [Color(hex: 0x0D5A63), Color(hex: 0x123E78), Color(hex: 0x0A1C3C)]
        case .cleanup: return [Color(hex: 0x0E6150), Color(hex: 0x0F4458), Color(hex: 0x0A2232)]
        case .protection: return [Color(hex: 0x0F5596), Color(hex: 0x15347A), Color(hex: 0x0B1A42)]
        case .performance: return [Color(hex: 0x8A5410), Color(hex: 0x5E3018), Color(hex: 0x2A140C)]
        case .applications: return [Color(hex: 0x2F4FA8), Color(hex: 0x2A2D80), Color(hex: 0x14133E)]
        case .clutter: return [Color(hex: 0x8A3256), Color(hex: 0x5A2046), Color(hex: 0x240F22)]
        case .spaceLens: return [Color(hex: 0x0C6A7C), Color(hex: 0x0F4566), Color(hex: 0x081F33)]
        case .wipe: return [Color(hex: 0x33508C), Color(hex: 0x24325F), Color(hex: 0x0E1530)]
        }
    }

    var section: String? {
        switch self {
        case .smartCare: return nil
        case .cleanup: return "BAKIM"
        case .applications: return "DÜZEN"
        case .wipe: return "ARAÇLAR"
        default: return nil
        }
    }
}

struct ModuleBackground: View {
    let module: Module

    var body: some View {
        ZStack {
            LinearGradient(colors: module.background, startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [module.tint.opacity(0.32), .clear],
                           center: UnitPoint(x: 0.72, y: 0.28), startRadius: 10, endRadius: 520)
            RadialGradient(colors: [Color.white.opacity(0.06), .clear],
                           center: .topLeading, startRadius: 10, endRadius: 600)
            ParticleField(count: 70)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.5), value: module)
    }
}

/// Slowly drifting points of light. Rendered by Core Animation's emitter on the render server,
/// so the app itself does no per-frame work (a SwiftUI Canvas timeline cost ~25% CPU).
struct ParticleField: NSViewRepresentable {
    var count = 60

    func makeNSView(context: Context) -> ParticleView { ParticleView(count: count) }
    func updateNSView(_ view: ParticleView, context: Context) {}
}

final class ParticleView: NSView {
    private let emitter = CAEmitterLayer()

    init(count: Int) {
        super.init(frame: .zero)
        wantsLayer = true
        layer = CALayer()
        layer?.masksToBounds = true

        let cell = CAEmitterCell()
        cell.contents = Self.dotImage
        cell.lifetime = 24
        cell.lifetimeRange = 10
        cell.birthRate = Float(count) / 24
        cell.velocity = 7
        cell.velocityRange = 5
        cell.emissionLongitude = .pi / 2
        cell.emissionRange = .pi / 6
        cell.scale = 0.16
        cell.scaleRange = 0.12
        cell.alphaRange = 0.5
        cell.alphaSpeed = -0.025
        cell.color = NSColor(white: 1, alpha: 0.75).cgColor

        emitter.emitterShape = .rectangle
        emitter.emitterMode = .surface
        emitter.renderMode = .additive
        emitter.emitterCells = [cell]
        // Start as if it had been running for a while, so the sky is already full.
        emitter.beginTime = CACurrentMediaTime() - 30
        layer?.addSublayer(emitter)
    }

    required init?(coder: NSCoder) { fatalError() }

    override func layout() {
        super.layout()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        emitter.frame = bounds
        emitter.emitterPosition = CGPoint(x: bounds.midX, y: bounds.midY)
        emitter.emitterSize = bounds.size
        CATransaction.commit()
    }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    private static let dotImage: CGImage? = {
        let size = 16
        guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
        let colors = [CGColor(gray: 1, alpha: 1), CGColor(gray: 1, alpha: 0)] as CFArray
        let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceGray(), colors: colors, locations: [0, 1])!
        let c = CGPoint(x: size / 2, y: size / 2)
        ctx.drawRadialGradient(gradient, startCenter: c, startRadius: 0, endCenter: c, endRadius: CGFloat(size) / 2, options: [])
        return ctx.makeImage()
    }()
}

struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
}
