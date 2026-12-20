import SwiftUI

struct CleanupView: View {
    @EnvironmentObject var engine: CleanupEngine
    @EnvironmentObject var monitor: SystemMonitor
    private let module = Module.cleanup

    var body: some View {
        switch engine.phase {
        case .idle:
            LandingView(module: module,
                        headline: "Gereksiz dosyalara veda edin",
                        detail: "Önbellekler, günlük dosyaları, geliştirici araçlarının bıraktıkları ve unutulmuş kurulum dosyaları zamanla çok yer kaplar. Ferah bunları bulur; neyin silineceğine siz karar verirsiniz.",
                        features: [
                            Feature(icon: "shippingbox", title: "Sistem ve uygulama önbellekleri", detail: "Önbellekler, günlük dosyaları, Xcode ve paket yöneticisi dosyaları."),
                            Feature(icon: "globe", title: "Tarayıcı önbellekleri", detail: "Safari, Chrome, Firefox, Edge, Brave ve Arc."),
                            Feature(icon: "trash", title: "Çöp Kutusu ve kurulum dosyaları", detail: "Kullanılmış .dmg/.pkg dosyaları ve eski iOS yazılımları."),
                        ]) {
                Task { await engine.scan() }
            }
        case .scanning:
            ScanningView(module: module, title: "Gereksiz dosyalar aranıyor…", status: engine.status, progress: engine.progress)
        case .working:
            ScanningView(module: module, title: "Temizleniyor…", status: "Seçilen öğeler kaldırılıyor")
        case .done:
            DoneView(module: module,
                     title: "\(Fmt.bytes(engine.lastFreed)) temizlendi",
                     subtitle: engine.lastFailed > 0
                        ? "\(engine.lastFailed) öğe kullanımda ya da korumalı olduğu için atlandı."
                        : "Mac'inizde artık daha fazla boş alan var.") {
                engine.reset()
            }
        case .results:
            if engine.categories.isEmpty {
                DoneView(module: module, title: "Her şey tertemiz", subtitle: "Temizlenecek gereksiz dosya bulunamadı.", symbol: "sparkles") {
                    engine.reset()
                }
            } else {
                CleanupResults()
            }
        }
    }
}

struct CleanupResults: View {
    @EnvironmentObject var engine: CleanupEngine
    private let tint = Module.cleanup.tint

    var body: some View {
        ReviewShell(module: .cleanup,
                    title: "\(Fmt.bytes(engine.totalFound)) gereksiz dosya bulundu",
                    subtitle: "Silmeden önce listeyi gözden geçirin. Önbellekler kalıcı olarak silinir, kişisel dosyalar Çöp Kutusu'na taşınır.",
                    onBack: { engine.reset() }) {
            HStack(spacing: 14) {
                ScrollView {
                    VStack(spacing: 4) {
                        ForEach(engine.categories) { c in
                            categoryRow(c)
                        }
                    }
                    .padding(6)
                }
                .frame(width: 330)
                .background(RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.04)))

                itemsPane
                    .frame(maxWidth: .infinity)
                    .background(RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.04)))
            }
        } footer: {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Fmt.bytes(engine.totalSelected)) seçildi").font(.system(size: 15, weight: .semibold))
                Text("\(engine.selectedCount) öğe").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            PillButton(title: "Temizle", tint: tint, disabled: engine.totalSelected == 0) {
                let trash = engine.selectedTrashSize
                if trash > 0, !Confirm.ask("Çöp Kutusu da boşaltılsın mı?",
                                           "Seçimde Çöp Kutusu'ndaki \(Fmt.bytes(trash)) öğe de var. Bunlar kalıcı olarak silinir ve geri alınamaz.",
                                           button: "Temizle") { return }
                Task { await engine.clean() }
            }
        }
    }

    private func categoryRow(_ c: JunkCategory) -> some View {
        let isFocused = engine.focused == c.id
        return HStack(spacing: 10) {
            CheckBox(state: c.checkState, tint: tint) { engine.toggleCategory(c.id) }
            Image(systemName: c.def.icon)
                .font(.system(size: 14))
                .foregroundStyle(tint)
                .frame(width: 22)
            VStack(alignment: .leading, spacing: 1) {
                Text(c.def.title).font(.system(size: 13, weight: .medium))
                Text("\(c.items.count) öğe").font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            }
            Spacer()
            Text(Fmt.bytes(c.total)).font(.system(size: 12, weight: .semibold)).monospacedDigit()
        }
        .padding(.horizontal, 10)
        .frame(height: 46)
        .background(RowBackground(highlighted: isFocused))
        .contentShape(Rectangle())
        .onTapGesture { engine.focused = c.id }
    }

    @ViewBuilder private var itemsPane: some View {
        if let c = engine.categories.first(where: { $0.id == engine.focused }) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(c.def.title).font(.system(size: 16, weight: .bold))
                    Text(c.def.subtitle).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                }
                .padding(16)
                Divider().overlay(.white.opacity(0.08))
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(c.items) { item in
                            JunkItemRow(item: item, tint: tint) {
                                engine.toggleItem(category: c.id, item: item.id)
                            }
                        }
                    }
                    .padding(8)
                }
            }
        } else {
            EmptyHint(symbol: "hand.point.left", text: "Ayrıntılarını görmek için bir kategori seçin.")
        }
    }
}

struct JunkItemRow: View {
    let item: JunkItem
    let tint: Color
    let toggle: () -> Void

    var body: some View {
        let app = AppLookup.looksLikeBundleID(item.name) ? AppLookup.info(bundleID: item.name) : nil
        HStack(spacing: 10) {
            CheckBox(isOn: item.selected, tint: tint, action: toggle)
            if let app {
                Image(nsImage: app.icon).resizable().frame(width: 24, height: 24)
            } else {
                FileIcon(url: item.url, size: 24)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(app?.name ?? item.name).font(.system(size: 12, weight: .medium)).lineLimit(1)
                Text(Fmt.shortPath(item.url)).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                    .lineLimit(1).truncationMode(.middle)
            }
            Spacer()
            Text(Fmt.bytes(item.size)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.75))
        }
        .padding(.horizontal, 10)
        .frame(height: 40)
        .background(RowBackground())
        .contentShape(Rectangle())
        .onTapGesture(perform: toggle)
        .revealContextMenu(item.url)
    }
}
