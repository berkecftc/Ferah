import SwiftUI
import AppKit

// MARK: - Cards & buttons

struct GlassCard<Content: View>: View {
    var padding: CGFloat = 16
    var radius: CGFloat = 16
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous).fill(.white.opacity(0.06)))
            .overlay(RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(.white.opacity(0.09)))
    }
}

struct PillButton: View {
    let title: String
    var icon: String? = nil
    let tint: Color
    var disabled = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color.black.opacity(0.82))
            .padding(.horizontal, 36)
            .frame(height: 46)
            .background(Capsule().fill(LinearGradient(colors: [tint, tint.opacity(0.72)], startPoint: .top, endPoint: .bottom)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1).blendMode(.overlay))
            .shadow(color: tint.opacity(hover ? 0.65 : 0.4), radius: hover ? 22 : 14, y: 4)
            .scaleEffect(hover && !disabled ? 1.03 : 1)
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
        .onHover { h in withAnimation(.easeOut(duration: 0.15)) { hover = h } }
    }
}

struct GhostButton: View {
    let title: String
    var icon: String? = nil
    var small = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.system(size: small ? 11 : 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.9))
            .padding(.horizontal, small ? 10 : 16)
            .frame(height: small ? 24 : 32)
            .background(Capsule().fill(.white.opacity(hover ? 0.16 : 0.09)))
            .overlay(Capsule().strokeBorder(.white.opacity(0.14)))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .onHover { hover = $0 }
    }
}

struct BackButton: View {
    var title = "Baştan başla"
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: "chevron.left")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white.opacity(0.7))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Check boxes

enum CheckState { case on, off, mixed }

struct CheckBox: View {
    let state: CheckState
    let tint: Color
    let action: () -> Void

    init(state: CheckState, tint: Color, action: @escaping () -> Void) {
        self.state = state; self.tint = tint; self.action = action
    }

    init(isOn: Bool, tint: Color, action: @escaping () -> Void) {
        self.init(state: isOn ? .on : .off, tint: tint, action: action)
    }

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(state == .off ? Color.clear : tint)
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(state == .off ? .white.opacity(0.35) : tint, lineWidth: 1.5)
                if state == .on {
                    Image(systemName: "checkmark").font(.system(size: 10, weight: .heavy)).foregroundStyle(.black.opacity(0.8))
                } else if state == .mixed {
                    Image(systemName: "minus").font(.system(size: 10, weight: .heavy)).foregroundStyle(.black.opacity(0.8))
                }
            }
            .frame(width: 18, height: 18)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Hero / progress

struct HeroIcon: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 220
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle().fill(tint.opacity(0.07))
                .frame(width: size, height: size)
                .scaleEffect(pulse ? 1.06 : 0.96)
            Circle().fill(tint.opacity(0.11))
                .frame(width: size * 0.74, height: size * 0.74)
                .scaleEffect(pulse ? 0.98 : 1.03)
            RoundedRectangle(cornerRadius: size * 0.15, style: .continuous)
                .fill(LinearGradient(colors: [tint, tint.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: size * 0.46, height: size * 0.46)
                .rotationEffect(.degrees(pulse ? 4 : -4))
                .shadow(color: tint.opacity(0.6), radius: 30)
            Image(systemName: symbol)
                .font(.system(size: size * 0.19, weight: .semibold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) { pulse = true }
        }
    }
}

struct ProgressRing: View {
    let progress: Double
    let tint: Color
    var size: CGFloat = 210
    var lineWidth: CGFloat = 14
    var showLabel = true

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.005, min(1, progress)))
                .stroke(AngularGradient(colors: [tint.opacity(0.35), tint], center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: tint.opacity(0.5), radius: 10)
                .animation(.easeOut(duration: 0.35), value: progress)
            if showLabel {
                Text(Fmt.percent(progress))
                    .font(.system(size: size * 0.17, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            }
        }
        .frame(width: size, height: size)
    }
}

struct SpinnerRing: View {
    let tint: Color
    var size: CGFloat = 210
    var lineWidth: CGFloat = 14
    @State private var spin = false

    var body: some View {
        ZStack {
            Circle().stroke(.white.opacity(0.08), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: 0.28)
                .stroke(AngularGradient(colors: [tint.opacity(0), tint], center: .center),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(spin ? 360 : 0))
                .shadow(color: tint.opacity(0.5), radius: 10)
        }
        .frame(width: size, height: size)
        .onAppear {
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) { spin = true }
        }
    }
}

struct Bar: View {
    let value: Double
    let tint: Color
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.1))
                Capsule().fill(LinearGradient(colors: [tint.opacity(0.7), tint], startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(height, g.size.width * min(1, max(0, value))))
                    .animation(.easeOut(duration: 0.4), value: value)
            }
        }
        .frame(height: height)
    }
}

struct Sparkline: View {
    let values: [Double]
    let tint: Color
    var maxValue: Double? = nil

    var body: some View {
        GeometryReader { g in
            let top = max(maxValue ?? (values.max() ?? 1), 0.0001)
            let pts = values.enumerated().map { i, v in
                CGPoint(x: values.count > 1 ? g.size.width * CGFloat(i) / CGFloat(values.count - 1) : 0,
                        y: g.size.height * (1 - CGFloat(min(v / top, 1))))
            }
            ZStack {
                Path { p in
                    guard let first = pts.first else { return }
                    p.move(to: CGPoint(x: first.x, y: g.size.height))
                    pts.forEach { p.addLine(to: $0) }
                    p.addLine(to: CGPoint(x: pts.last!.x, y: g.size.height))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [tint.opacity(0.35), tint.opacity(0)], startPoint: .top, endPoint: .bottom))
                Path { p in
                    guard let first = pts.first else { return }
                    p.move(to: first)
                    pts.dropFirst().forEach { p.addLine(to: $0) }
                }
                .stroke(tint, style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
        }
    }
}

// MARK: - Phase screens

struct Feature: Identifiable {
    let id = UUID()
    let icon: String
    let title: String
    let detail: String
}

struct LandingView: View {
    let module: Module
    let headline: String
    let detail: String
    let features: [Feature]
    var buttonTitle = "Tara"
    var accessory: AnyView? = nil
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 30)
            HStack(spacing: 56) {
                VStack(alignment: .leading, spacing: 16) {
                    Text(module.title.uppercased(with: Locale(identifier: "tr")))
                        .font(.system(size: 11, weight: .bold)).kerning(1.6)
                        .foregroundStyle(module.tint)
                    Text(headline)
                        .font(.system(size: 32, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                    Text(detail)
                        .font(.system(size: 14))
                        .foregroundStyle(.white.opacity(0.68))
                        .fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 14) {
                        ForEach(features) { f in
                            HStack(alignment: .top, spacing: 12) {
                                Image(systemName: f.icon)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(module.tint)
                                    .frame(width: 24)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.title).font(.system(size: 13, weight: .semibold))
                                    Text(f.detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.58))
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                        }
                    }
                    .padding(.top, 8)
                    if let accessory { accessory.padding(.top, 6) }
                }
                .frame(maxWidth: 400, alignment: .leading)
                HeroIcon(symbol: module.icon, tint: module.tint, size: 250)
            }
            Spacer(minLength: 30)
            PillButton(title: buttonTitle, tint: module.tint, action: action)
                .padding(.bottom, 44)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct ScanningView: View {
    let module: Module
    let title: String
    var status: String = ""
    var progress: Double? = nil
    var onStop: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 26) {
            Spacer()
            ZStack {
                if let progress {
                    ProgressRing(progress: progress, tint: module.tint)
                } else {
                    SpinnerRing(tint: module.tint)
                    Image(systemName: module.icon)
                        .font(.system(size: 46, weight: .semibold))
                        .foregroundStyle(module.tint)
                }
            }
            Text(title).font(.system(size: 22, weight: .bold))
            Text(status.isEmpty ? " " : status)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
                .lineLimit(1).truncationMode(.middle)
                .frame(maxWidth: 520)
            Spacer()
            if let onStop {
                GhostButton(title: "Durdur", icon: "stop.fill", action: onStop).padding(.bottom, 44)
            } else {
                Color.clear.frame(height: 76)
            }
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct DoneView: View {
    let module: Module
    let title: String
    let subtitle: String
    var symbol = "checkmark"
    var buttonTitle = "Tamam"
    let action: () -> Void
    @State private var appear = false

    var body: some View {
        VStack(spacing: 18) {
            Spacer()
            ZStack {
                Circle().fill(module.tint.opacity(0.1)).frame(width: 230, height: 230)
                Circle().fill(LinearGradient(colors: [module.tint, module.tint.opacity(0.55)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 120, height: 120)
                    .shadow(color: module.tint.opacity(0.6), radius: 30)
                Image(systemName: symbol).font(.system(size: 50, weight: .bold)).foregroundStyle(.white)
            }
            .scaleEffect(appear ? 1 : 0.6).opacity(appear ? 1 : 0)
            Text(title).font(.system(size: 28, weight: .bold)).multilineTextAlignment(.center)
            Text(subtitle).font(.system(size: 14)).foregroundStyle(.white.opacity(0.65)).multilineTextAlignment(.center)
                .frame(maxWidth: 480)
            Spacer()
            PillButton(title: buttonTitle, tint: module.tint, action: action).padding(.bottom, 44)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { withAnimation(.spring(response: 0.5, dampingFraction: 0.6)) { appear = true } }
    }
}

struct ReviewShell<Content: View, Footer: View>: View {
    let module: Module
    let title: String
    let subtitle: String
    var onBack: (() -> Void)? = nil
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                if let onBack { BackButton(action: onBack) }
                Spacer()
            }
            .frame(height: 22)
            .padding(.top, 16)
            .padding(.horizontal, 28)

            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 24, weight: .bold))
                Text(subtitle).font(.system(size: 13)).foregroundStyle(.white.opacity(0.6))
            }
            .padding(.horizontal, 28)
            .padding(.top, 8)
            .padding(.bottom, 16)

            content
                .padding(.horizontal, 28)
                .frame(maxHeight: .infinity)

            HStack(spacing: 14) { footer }
                .padding(.horizontal, 28)
                .padding(.vertical, 18)
        }
        .foregroundStyle(.white)
    }
}

struct TabChips<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var selection: T
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            ForEach(items, id: \.0) { item in
                Button { selection = item.0 } label: {
                    Text(item.1)
                        .font(.system(size: 12, weight: .semibold))
                        .padding(.horizontal, 14).frame(height: 28)
                        .foregroundStyle(selection == item.0 ? Color.black.opacity(0.8) : .white.opacity(0.8))
                        .background(Capsule().fill(selection == item.0 ? tint : .white.opacity(0.07)))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - Rows

struct FileIcon: View {
    let url: URL
    var size: CGFloat = 28
    var body: some View {
        Image(nsImage: NSWorkspace.shared.icon(forFile: url.path))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
    }
}

struct RowBackground: View {
    var highlighted = false
    var body: some View {
        RoundedRectangle(cornerRadius: 10, style: .continuous)
            .fill(.white.opacity(highlighted ? 0.12 : 0.04))
    }
}

struct EmptyHint: View {
    let symbol: String
    let text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.system(size: 34)).foregroundStyle(.white.opacity(0.35))
            Text(text).font(.system(size: 13)).foregroundStyle(.white.opacity(0.55)).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(30)
    }
}

extension View {
    func revealContextMenu(_ url: URL) -> some View {
        contextMenu {
            Button("Finder'da Göster") { NSWorkspace.shared.activateFileViewerSelecting([url]) }
            Button("Yolu Kopyala") {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(url.path, forType: .string)
            }
        }
    }
}
