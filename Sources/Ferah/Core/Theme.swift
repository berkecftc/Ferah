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
        case .clutter: return "Dağınıklık"
        case .spaceLens: return "Alan Haritası"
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
        case .smartCare: return [Color(hex: 0x0F3A3F), Color(hex: 0x0A1E2A)]
        case .cleanup: return [Color(hex: 0x113A2A), Color(hex: 0x0A1C1E)]
        case .protection: return [Color(hex: 0x0F2E4C), Color(hex: 0x0A1628)]
        case .performance: return [Color(hex: 0x3A2B12), Color(hex: 0x1A140A)]
        case .applications: return [Color(hex: 0x2A2252), Color(hex: 0x130F2C)]
        case .clutter: return [Color(hex: 0x3D1E30), Color(hex: 0x1C0E18)]
        case .spaceLens: return [Color(hex: 0x0F3442), Color(hex: 0x081820)]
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
            RadialGradient(colors: [module.tint.opacity(0.26), .clear],
                           center: .topTrailing, startRadius: 10, endRadius: 560)
            RadialGradient(colors: [module.tint.opacity(0.10), .clear],
                           center: .bottomLeading, startRadius: 10, endRadius: 460)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.45), value: module)
    }
}
