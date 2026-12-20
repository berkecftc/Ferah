import SwiftUI
import AppKit

struct ApplicationsView: View {
    @EnvironmentObject var engine: AppsEngine
    private let module = Module.applications

    var body: some View {
        switch engine.phase {
        case .idle:
            LandingView(module: module,
                        headline: "Uygulamalarınızı tek yerden yönetin",
                        detail: "Uygulamaları tüm destek dosyalarıyla birlikte eksiksiz kaldırın, bozulanları sıfırlayın, güncellemeleri tek bakışta görün.",
                        features: [
                            Feature(icon: "trash.square", title: "Eksiksiz kaldırma", detail: "Uygulamayı, Kitaplık klasöründe bıraktığı dosyalarla birlikte siler."),
                            Feature(icon: "arrow.down.circle", title: "Güncellemeler", detail: "Yüklü uygulamaların yeni sürümü çıkmış mı, kontrol eder."),
                            Feature(icon: "puzzlepiece.extension", title: "Kalıntılar", detail: "Silinmiş uygulamalardan geride kalan dosyaları bulur."),
                        ]) {
                Task { await engine.scan() }
            }
        case .scanning, .working, .done:
            ScanningView(module: module, title: "Uygulamalar inceleniyor…", status: engine.status, progress: engine.progress)
        case .results:
            ApplicationsResults()
        }
    }
}

struct ApplicationsResults: View {
    enum Tab: String { case uninstaller, updater, leftovers }
    enum Sort: String { case name, size }
    @EnvironmentObject var engine: AppsEngine
    // Kept per window so switching modules and coming back keeps the same tab, sort and search.
    @SceneStorage("apps.tab") private var tab: Tab = .uninstaller
    @SceneStorage("apps.sort") private var sort: Sort = .size
    @SceneStorage("apps.search") private var search = ""
    @State private var confirmUninstall: AppInfo?
    private let tint = Module.applications.tint

    var body: some View {
        ReviewShell(module: .applications,
                    title: "\(engine.apps.count) uygulama",
                    subtitle: "Toplam \(Fmt.bytes(engine.apps.compactMap(\.size).reduce(0, +))) · \(engine.updates.count) güncelleme · \(engine.orphans.count) olası kalıntı",
                    onBack: { engine.reset() }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    TabChips(items: [(Tab.uninstaller, "Kaldır"), (.updater, "Güncellemeler (\(engine.updates.count))"),
                                     (.leftovers, "Kalıntılar (\(engine.orphans.count))")],
                             selection: $tab, tint: tint)
                    Spacer()
                    if let m = engine.message {
                        Text(m).font(.system(size: 11)).foregroundStyle(tint).lineLimit(1)
                    }
                }
                switch tab {
                case .uninstaller: uninstaller
                case .updater: updater
                case .leftovers: leftovers
                }
            }
        } footer: {
            footer
        }
        .alert(item: $confirmUninstall) { app in
            Alert(title: Text("\(app.name) kaldırılsın mı?"),
                  message: Text("Uygulama ve seçili destek dosyaları Çöp Kutusu'na taşınacak."),
                  primaryButton: .destructive(Text("Kaldır")) { Task { await engine.uninstall(app) } },
                  secondaryButton: .cancel(Text("Vazgeç")))
        }
    }

    @ViewBuilder private var footer: some View {
        switch tab {
        case .uninstaller:
            if let app = engine.selectedApp {
                let extra = engine.leftovers.filter(\.selected).reduce(0) { $0 + $1.size }
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Fmt.bytes((app.size ?? 0) + extra)) boşalacak").font(.system(size: 14, weight: .semibold))
                    Text("Uygulama ve \(engine.leftovers.filter(\.selected).count) destek dosyası").font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
                }
                Spacer()
                GhostButton(title: "Sıfırla", icon: "arrow.counterclockwise") {
                    guard Confirm.ask("\(app.name) sıfırlansın mı?",
                                      "Uygulama yerinde kalır; ayarları ve verileri Çöp Kutusu'na taşınır. Uygulamadaki oturumlarınız kapanabilir.",
                                      button: "Sıfırla") else { return }
                    Task { await engine.resetApp(app) }
                }
                    .disabled(engine.busy || engine.leftovers.filter(\.selected).isEmpty)
                    .help("Uygulamayı bırakıp yalnızca ayar ve verilerini siler.")
                PillButton(title: "Kaldır", tint: tint, disabled: engine.busy) { confirmUninstall = app }
            } else {
                Spacer()
            }
        case .updater:
            Text(engine.checkingUpdates ? "Kontrol ediliyor…" : "Kendi güncelleyicisi olan uygulamalar kontrol edilir.")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
            Spacer()
            GhostButton(title: "App Store güncellemeleri", icon: "bag") {
                NSWorkspace.shared.open(URL(string: "macappstore://showUpdatesPage")!)
            }
            GhostButton(title: "Yeniden denetle", icon: "arrow.clockwise") { Task { await engine.checkUpdates() } }
        case .leftovers:
            let sel = engine.orphans.filter(\.selected)
            Text("\(Fmt.bytes(sel.reduce(0) { $0 + $1.size })) seçildi").font(.system(size: 14, weight: .semibold))
            Spacer()
            PillButton(title: "Çöp Kutusu'na taşı", tint: tint, disabled: sel.isEmpty || engine.busy) {
                Task { await engine.removeOrphans() }
            }
        }
    }

    private var sortedApps: [AppInfo] {
        let list = search.isEmpty ? engine.apps : engine.apps.filter { $0.name.localizedCaseInsensitiveContains(search) }
        switch sort {
        case .name: return list
        case .size: return list.sorted { ($0.size ?? 0) > ($1.size ?? 0) }
        }
    }

    private var uninstaller: some View {
        HStack(spacing: 14) {
            VStack(spacing: 8) {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.white.opacity(0.5))
                    TextField("Ara", text: $search).textFieldStyle(.plain)
                    Picker("", selection: $sort) {
                        Text("Boyut").tag(Sort.size)
                        Text("Ad").tag(Sort.name)
                    }
                    .pickerStyle(.segmented).labelsHidden().frame(width: 110)
                }
                .padding(.horizontal, 10).frame(height: 34)
                .background(RoundedRectangle(cornerRadius: 9).fill(.white.opacity(0.07)))
                ScrollView {
                    LazyVStack(spacing: 2) {
                        ForEach(sortedApps) { app in
                            HStack(spacing: 10) {
                                FileIcon(url: app.url, size: 30)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(app.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                                    Text(app.version.isEmpty ? app.source : "\(app.version) · \(app.source)")
                                        .font(.system(size: 10)).foregroundStyle(.white.opacity(0.5))
                                }
                                Spacer()
                                Text(app.size.map(Fmt.bytes) ?? "…").font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
                            }
                            .padding(.horizontal, 10).frame(height: 44)
                            .background(RowBackground(highlighted: engine.selectedAppID == app.id))
                            .contentShape(Rectangle())
                            .onTapGesture { Task { await engine.select(app.id) } }
                            .revealContextMenu(app.url)
                        }
                    }
                }
            }
            .frame(width: 330)

            detailPane
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(RoundedRectangle(cornerRadius: 16).fill(.white.opacity(0.04)))
        }
    }

    @ViewBuilder private var detailPane: some View {
        if let app = engine.selectedApp {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 14) {
                    FileIcon(url: app.url, size: 64)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(app.name).font(.system(size: 20, weight: .bold))
                        Text(app.bundleID).font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.5))
                        Text("Sürüm \(app.version) · \(app.size.map(Fmt.bytes) ?? "…") · \(app.source)")
                            .font(.system(size: 11)).foregroundStyle(.white.opacity(0.6))
                    }
                    Spacer()
                }
                .padding(18)
                Divider().overlay(.white.opacity(0.08))
                Text("Destek dosyaları").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.7))
                    .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 6)
                if engine.leftovers.isEmpty {
                    EmptyHint(symbol: "checkmark.circle", text: "Bu uygulamaya ait destek dosyası bulunamadı.")
                } else {
                    ScrollView {
                        VStack(spacing: 2) {
                            ForEach(engine.leftovers) { l in
                                HStack(spacing: 10) {
                                    CheckBox(isOn: l.selected, tint: tint) {
                                        if let i = engine.leftovers.firstIndex(of: l) { engine.leftovers[i].selected.toggle() }
                                    }
                                    FileIcon(url: l.url, size: 22)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(l.kind).font(.system(size: 12, weight: .medium))
                                        Text(Fmt.shortPath(l.url)).font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                                            .lineLimit(1).truncationMode(.middle)
                                    }
                                    Spacer()
                                    Text(Fmt.bytes(l.size)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
                                }
                                .padding(.horizontal, 10).frame(height: 40)
                                .background(RowBackground())
                                .revealContextMenu(l.url)
                            }
                        }
                        .padding(.horizontal, 10)
                    }
                }
            }
        } else {
            EmptyHint(symbol: "square.stack.3d.up", text: "Ayrıntılar için bir uygulama seçin.")
        }
    }

    private var updater: some View {
        ScrollView {
            VStack(spacing: 6) {
                if engine.updates.isEmpty {
                    EmptyHint(symbol: engine.checkingUpdates ? "hourglass" : "checkmark.seal",
                              text: engine.checkingUpdates ? "Güncellemeler denetleniyor…" : "Tüm uygulamalarınız güncel görünüyor.")
                        .frame(height: 300)
                }
                ForEach(engine.updates) { u in
                    let app = engine.apps.first { $0.id == u.appID }
                    HStack(spacing: 12) {
                        if let app { FileIcon(url: app.url, size: 36) }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(u.name).font(.system(size: 13, weight: .semibold))
                            HStack(spacing: 6) {
                                Text(u.current).foregroundStyle(.white.opacity(0.55))
                                Image(systemName: "arrow.right").font(.system(size: 9))
                                Text(u.latest).foregroundStyle(tint).fontWeight(.semibold)
                            }
                            .font(.system(size: 11))
                        }
                        Spacer()
                        if let app {
                            GhostButton(title: "Uygulamayı aç", small: true) { NSWorkspace.shared.open(app.url) }
                        }
                        if let link = u.downloadURL {
                            GhostButton(title: "İndir", icon: "arrow.down.circle", small: true) { NSWorkspace.shared.open(link) }
                        }
                    }
                    .padding(.horizontal, 12).frame(height: 58)
                    .background(RowBackground())
                }
            }
        }
    }

    private var leftovers: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Bu dosyaların ait olduğu uygulama Mac'inizde bulunamadı. Tanımadığınız öğeleri seçmeden önce adlarını kontrol edin.")
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
            ScrollView {
                LazyVStack(spacing: 2) {
                    if engine.orphans.isEmpty {
                        EmptyHint(symbol: "sparkles", text: "Kalıntı dosya bulunamadı.").frame(height: 260)
                    }
                    ForEach(engine.orphans) { o in
                        HStack(spacing: 10) {
                            CheckBox(isOn: o.selected, tint: tint) {
                                if let i = engine.orphans.firstIndex(of: o) { engine.orphans[i].selected.toggle() }
                            }
                            FileIcon(url: o.url, size: 22)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(o.url.lastPathComponent).font(.system(size: 12, weight: .medium)).lineLimit(1)
                                Text("\(o.kind) · \(Fmt.shortPath(o.url.deletingLastPathComponent()))")
                                    .font(.system(size: 10)).foregroundStyle(.white.opacity(0.45))
                            }
                            Spacer()
                            Text(Fmt.bytes(o.size)).font(.system(size: 11)).monospacedDigit().foregroundStyle(.white.opacity(0.7))
                        }
                        .padding(.horizontal, 10).frame(height: 40)
                        .background(RowBackground())
                        .revealContextMenu(o.url)
                    }
                }
            }
        }
    }
}
