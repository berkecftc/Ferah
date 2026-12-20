import SwiftUI
import AppKit

struct SpaceLensView: View {
    @EnvironmentObject var engine: SpaceLensEngine
    private let module = Module.spaceLens

    var body: some View {
        switch engine.phase {
        case .idle:
            LandingView(module: module,
                        headline: "Diskinizin haritasını çıkarın",
                        detail: "Klasörleri boyutlarıyla orantılı kutular olarak görün. Büyük kutulara tıklayıp derinlere inin, gereksiz olanları seçip kaldırın.",
                        features: [
                            Feature(icon: "square.grid.3x3.square", title: "Görsel harita", detail: "Hangi klasörün ne kadar yer kapladığı tek bakışta."),
                            Feature(icon: "arrow.down.right.and.arrow.up.left", title: "Derinlemesine gezinme", detail: "Kutulara tıklayarak alt klasörlere inin."),
                            Feature(icon: "hand.tap", title: "Doğrudan temizlik", detail: "Seçtiklerinizi Çöp Kutusu'na taşıyın."),
                        ],
                        buttonTitle: "Ev klasörünü tara",
                        accessory: AnyView(
                            HStack(spacing: 8) {
                                GhostButton(title: "Tüm disk", icon: "internaldrive", small: true) {
                                    Task { await engine.start(at: URL(fileURLWithPath: "/")) }
                                }
                                GhostButton(title: "Klasör seç…", icon: "folder", small: true) { pickFolder() }
                            }
                        )) {
                Task { await engine.start(at: FileOps.home) }
            }
        case .scanning, .working, .done:
            ScanningView(module: module, title: "Klasör boyutları hesaplanıyor…", status: engine.status, progress: engine.progress,
                         onStop: { engine.stop() })
        case .results:
            SpaceLensResults()
        }
    }

    private func pickFolder() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.prompt = "Tara"
        if panel.runModal() == .OK, let url = panel.url {
            Task { await engine.start(at: url) }
        }
    }
}

struct SpaceLensResults: View {
    @EnvironmentObject var engine: SpaceLensEngine
    private let tint = Module.spaceLens.tint
    private let palette: [Color] = [0x3FD9E8, 0x5BE38F, 0xA48BFF, 0xFFBE4D, 0xFF8BA7, 0x5CC8FF, 0x7EE0C3, 0xF59ADF, 0xC4E25B, 0xFF9F6B]
        .map { Color(hex: $0) }

    var body: some View {
        ReviewShell(module: .spaceLens,
                    title: Fmt.bytes(engine.currentTotal),
                    subtitle: Fmt.shortPath(engine.current),
                    onBack: { engine.reset() }) {
            VStack(alignment: .leading, spacing: 10) {
                breadcrumb
                HStack(spacing: 14) {
                    treemap
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    list.frame(width: 300)
                }
            }
        } footer: {
            if let m = engine.message {
                Text(m).font(.system(size: 11)).foregroundStyle(tint)
            }
            Spacer()
            Text("\(Fmt.bytes(engine.selectedSize)) seçildi").font(.system(size: 14, weight: .semibold))
            PillButton(title: "Çöp Kutusu'na taşı", tint: tint, disabled: engine.selected.isEmpty) {
                Task { await engine.removeSelected() }
            }
        }
    }

    private var breadcrumb: some View {
        HStack(spacing: 4) {
            Button { Task { await engine.up() } } label: { Image(systemName: "arrow.up.left.circle.fill").font(.system(size: 18)) }
                .buttonStyle(.plain).disabled(engine.trail.count <= 1).opacity(engine.trail.count <= 1 ? 0.3 : 1)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 4) {
                    ForEach(Array(engine.trail.enumerated()), id: \.offset) { i, u in
                        if i > 0 { Image(systemName: "chevron.right").font(.system(size: 9)).foregroundStyle(.white.opacity(0.4)) }
                        Button(u.path == "/" ? "Disk" : (u == FileOps.home ? "Ev" : u.lastPathComponent)) {
                            Task { await engine.goTo(index: i) }
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: i == engine.trail.count - 1 ? .bold : .regular))
                    }
                }
            }
            if engine.loading { ProgressView().controlSize(.small).padding(.leading, 6) }
        }
    }

    private var treemap: some View {
        GeometryReader { g in
            let shown = Array(engine.nodes.prefix(60))
            let rects = Treemap.layout(shown.map { Double($0.size) }, in: CGRect(origin: .zero, size: g.size))
            ZStack(alignment: .topLeading) {
                ForEach(Array(zip(shown, rects)), id: \.0.id) { node, rect in
                    tile(node, rect: rect, color: palette[abs(node.name.hashValue) % palette.count])
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.03)))
    }

    private func tile(_ node: LensNode, rect: CGRect, color: Color) -> some View {
        let isSel = engine.selected.contains(node.id)
        let isHover = engine.hovered == node.id
        return ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(LinearGradient(colors: [color.opacity(isHover ? 0.75 : 0.55), color.opacity(isHover ? 0.5 : 0.32)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(isSel ? Color.white : .black.opacity(0.25), lineWidth: isSel ? 2.5 : 1)
            if rect.width > 70 && rect.height > 34 {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 4) {
                        if node.isDirectory { Image(systemName: "folder.fill").font(.system(size: 9)) }
                        Text(node.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                    }
                    Text(Fmt.bytes(node.size)).font(.system(size: 10)).opacity(0.8)
                }
                .padding(6)
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.4), radius: 2)
            }
        }
        .frame(width: max(0, rect.width - 2), height: max(0, rect.height - 2))
        .offset(x: rect.minX + 1, y: rect.minY + 1)
        .onHover { h in engine.hovered = h ? node.id : (engine.hovered == node.id ? nil : engine.hovered) }
        .onTapGesture(count: 2) { Task { await engine.open(node) } }
        .onTapGesture { engine.toggle(node.id) }
        .help("\(node.name) · \(Fmt.bytes(node.size))\(node.isDirectory ? " — açmak için çift tıklayın" : "")")
        .revealContextMenu(node.url)
    }

    private var list: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                ForEach(engine.nodes) { n in
                    HStack(spacing: 8) {
                        CheckBox(isOn: engine.selected.contains(n.id), tint: tint) { engine.toggle(n.id) }
                        FileIcon(url: n.url, size: 20)
                        Text(n.name).font(.system(size: 12)).lineLimit(1)
                        Spacer()
                        Text(Fmt.bytes(n.size)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
                        if n.isDirectory {
                            Button { Task { await engine.open(n) } } label: { Image(systemName: "chevron.right") }
                                .buttonStyle(.plain).foregroundStyle(.white.opacity(0.5))
                        }
                    }
                    .padding(.horizontal, 8).frame(height: 34)
                    .background(RowBackground(highlighted: engine.hovered == n.id))
                    .onHover { h in if h { engine.hovered = n.id } }
                    .revealContextMenu(n.url)
                }
            }
            .padding(6)
        }
        .background(RoundedRectangle(cornerRadius: 14).fill(.white.opacity(0.04)))
    }
}
