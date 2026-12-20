import SwiftUI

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
    case smartCare, cleanup, protection, performance, applications, clutter, spaceLens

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
        }
    }

    var section: String? {
        switch self {
        case .smartCare: return nil
        case .cleanup: return "BAKIM"
        case .applications: return "DÜZEN"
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

/// Slowly drifting points of light.
struct ParticleField: View {
    var count = 60

    private struct Dot { let x, y, r, speed, phase, alpha: Double }
    private let dots: [Dot]

    init(count: Int = 60) {
        self.count = count
        var g = SeededRandom(seed: 42)
        dots = (0..<count).map { _ in
            Dot(x: g.next(), y: g.next(), r: 0.6 + g.next() * 1.6, speed: 0.004 + g.next() * 0.012,
                phase: g.next() * .pi * 2, alpha: 0.15 + g.next() * 0.45)
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 24)) { tl in
            Canvas { ctx, size in
                let t = tl.date.timeIntervalSinceReferenceDate
                for d in dots {
                    let y = (d.y - t * d.speed).truncatingRemainder(dividingBy: 1)
                    let py = (y < 0 ? y + 1 : y) * size.height
                    let px = d.x * size.width + sin(t * 0.3 + d.phase) * 6
                    let a = d.alpha * (0.6 + 0.4 * sin(t * 1.2 + d.phase))
                    ctx.fill(Path(ellipseIn: CGRect(x: px, y: py, width: d.r * 2, height: d.r * 2)),
                             with: .color(.white.opacity(a)))
                }
            }
        }
        .allowsHitTesting(false)
    }
}

struct SeededRandom {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> Double {
        state = state &* 6364136223846793005 &+ 1442695040888963407
        return Double(state >> 11) / Double(1 << 53)
    }
}
