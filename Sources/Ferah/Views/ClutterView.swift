import SwiftUI
import AppKit

struct ClutterView: View {
    @EnvironmentObject var engine: ClutterEngine
    private let module = Module.clutter

    var body: some View {
        switch engine.phase {
        case .idle:
            LandingView(module: module,
                        headline: "Dağınıklığı toparlayın",
                        detail: "Ev klasörünüzdeki büyük, uzun süredir açılmamış ve birebir aynı dosyaları bulur. Silinen her şey önce Çöp Kutusu'na gider.",
                        features: [
                            Feature(icon: "externaldrive.fill", title: "Büyük ve eski dosyalar", detail: "Yer kaplayan, aylardır dokunulmamış dosyalar."),
                            Feature(icon: "doc.on.doc", title: "Kopyalar", detail: "İçeriği birebir aynı olan dosyalar, SHA-256 ile doğrulanır."),
                            Feature(icon: "arrow.down.circle", title: "İndirilenler", detail: "İndirilenler klasöründe biriken büyük dosyalar."),
                        ]) {
                Task { await engine.scan() }
            }
        case .scanning:
            ScanningView(module: module, title: "\(engine.scanned.formatted()) dosya incelendi", status: engine.status,
                         onStop: { engine.stop() })
        case .working:
            ScanningView(module: module, title: "Çöp Kutusu'na taşınıyor…")
        case .done:
            DoneView(module: module, title: "\(Fmt.bytes(engine.lastFreed)) boşaltıldı",
                     subtitle: "Dosyalar Çöp Kutusu'nda. Fikrinizi değiştirirseniz oradan geri alabilirsiniz.",
                     buttonTitle: "Sonuçlara dön") {
                engine.phase = .results
            }
        case .results:
            ClutterResults()
        }
    }
}

struct ClutterResults: View {
    @EnvironmentObject var engine: ClutterEngine
    private let tint = Module.clutter.tint

    var body: some View {
        ReviewShell(module: .clutter,
                    title: "\(engine.large.count) büyük dosya, \(engine.duplicates.count) kopya grubu",
                    subtitle: "Kopyalar \(Fmt.bytes(engine.wasted)) boşa yer kaplıyor · \(engine.scanned.formatted()) dosya tarandı",
                    onBack: { engine.reset() }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    TabChips(items: [(ClutterEngine.Tab.large, "Büyük ve eski"), (.duplicates, "Kopyalar")],
                             selection: $engine.tab, tint: tint)
                    Spacer()
                    if engine.tab == .large {
                        Picker("", selection: $engine.filter) {
                            Text("Tümü").tag(ClutterEngine.Filter.all)
                            Text("1 GB üstü").tag(ClutterEngine.Filter.huge)
                            Text("1 yıldır açılmamış").tag(ClutterEngine.Filter.old)
                            Text("İndirilenler").tag(ClutterEngine.Filter.downloads)
                        }
                        .pickerStyle(.segmented).labelsHidden().frame(width: 420)
                    } else {
                        GhostButton(title: "Akıllı seçim", icon: "wand.and.stars", small: true) { engine.autoSelectDuplicates() }
                            .help("Her grupta en son kullanılan kopyayı bırakır, diğerlerini seçer.")
                    }
                }
                if engine.tab == .large { largeList } else { duplicateList }
            }
        } footer: {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Fmt.bytes(engine.selectedSize)) seçildi").font(.system(size: 15, weight: .semibold))
                Text("\(engine.selectedCount) dosya").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            PillButton(title: "Çöp Kutusu'na taşı", tint: tint, disabled: engine.selectedCount == 0 || engine.busy) {
                Task { await engine.removeSelected() }
            }
        }
    }

    private var largeList: some View {
        ScrollView {
            LazyVStack(spacing: 2) {
                if engine.filteredLarge.isEmpty {
                    EmptyHint(symbol: "tray", text: "Bu filtreye uyan dosya yok.").frame(height: 280)
                }
                ForEach(engine.filteredLarge) { f in
                    fileRow(f, subtitle: "\(Fmt.shortPath(f.url.deletingLastPathComponent())) · son kullanım \(Fmt.relative(f.lastUse))") {
                        engine.toggleLarge(f.id)
                    }
                }
            }
        }
    }

    private var duplicateList: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                if engine.duplicates.isEmpty {
                    EmptyHint(symbol: "doc.on.doc", text: "Kopya dosya bulunamadı.").frame(height: 280)
                }
                ForEach(engine.duplicates) { g in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack {
                            Text(g.files.first?.url.lastPathComponent ?? "").font(.system(size: 12, weight: .bold))
                            Text("· \(g.files.count) kopya · \(Fmt.bytes(g.wasted)) boşa").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                        }
                        .padding(.horizontal, 4).padding(.bottom, 2)
                        ForEach(g.files) { f in
                            fileRow(f, subtitle: "\(Fmt.shortPath(f.url.deletingLastPathComponent())) · \(Fmt.date(f.modified))") {
                                engine.toggleDuplicate(group: g.id, file: f.id)
                            }
                        }
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 12).fill(.white.opacity(0.03)))
                }
            }
        }
    }

    private func fileRow(_ f: ClutterFile, subtitle: String, toggle: @escaping () -> Void) -> some View {
        HStack(spacing: 10) {
            CheckBox(isOn: f.selected, tint: tint, action: toggle)
            FileIcon(url: f.url, size: 26)
            VStack(alignment: .leading, spacing: 1) {
                Text(f.url.lastPathComponent).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text(subtitle).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45)).lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Text(Fmt.bytes(f.size)).font(.system(size: 11, weight: .semibold)).monospacedDigit().foregroundStyle(.white.opacity(0.8))
            Button { NSWorkspace.shared.activateFileViewerSelecting([f.url]) } label: {
                Image(systemName: "magnifyingglass.circle").foregroundStyle(.white.opacity(0.45))
            }
            .buttonStyle(.plain).help("Finder'da göster")
        }
        .padding(.horizontal, 10).frame(height: 42)
        .background(RowBackground())
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .revealContextMenu(f.url)
    }
}
