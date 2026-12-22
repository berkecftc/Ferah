import SwiftUI

struct SmartCareView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var cleanup: CleanupEngine
    @EnvironmentObject var protection: ProtectionEngine
    @EnvironmentObject var performance: PerformanceEngine
    @EnvironmentObject var apps: AppsEngine
    @EnvironmentObject var access: AccessModel
    @EnvironmentObject var session: SmartCareSession
    @AppStorage("accessGuideShown") private var guideShown = false
    private let module = Module.smartCare

    var body: some View {
        ZStack {
            switch session.phase {
            case .idle: landing.transition(.opacity)
            case .scanning: CareScanView().transition(.opacity)
            case .results: plan.transition(.opacity)
            case .working: CareRunView().transition(.opacity)
            case .done: CareDoneView(open: perform).transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.35), value: session.phase)
    }

    private var landing: some View {
        LandingView(module: module,
                    headline: "Mac'inize tek tıkla bakım yapın",
                    detail: "Ferah önce Mac'inizi tarar ve ne yapacağını size gösterir. Siz onaylayınca hepsini sırayla yapar, her adımı da anlatır.",
                    features: [
                        Feature(icon: Module.cleanup.icon, title: "Temizlik", detail: "Yer kaplayan gereksiz dosyaları siler."),
                        Feature(icon: Module.protection.icon, title: "Koruma", detail: "Kapalı kalmış güvenlik ayarlarını açar."),
                        Feature(icon: Module.performance.icon, title: "Performans", detail: "Belleği boşaltır, takılan sistem kayıtlarını yeniler."),
                        Feature(icon: Module.applications.icon, title: "Uygulamalar", detail: "Güncellenmesi gerekenleri bildirir."),
                    ]) {
            // Asked once, before the first scan; after that the sidebar card is the reminder.
            guard !access.granted && !guideShown else { session.startScan(); return }
            guideShown = true
            access.afterGuide = { [session] in session.startScan() }
            access.showGuide = true
        }
    }

    // MARK: Plan

    private var plan: some View {
        let steps = session.plan()
        let chosen = steps.filter(\.isOn)
        let advice = session.advice()
        return ReviewShell(module: module, title: "Bakım planınız hazır",
                           subtitle: "Başlattığınızda işaretli adımlar sırayla yapılır. İstemediğiniz adımın işaretini kaldırın.",
                           onBack: { session.reset() }) {
            ScrollView {
                VStack(spacing: 14) {
                    ForEach([Module.cleanup, .protection, .performance]) { m in
                        PlanGroup(module: m, summary: summary(m, steps), steps: steps.filter { $0.module == m },
                                  toggle: session.toggle) { model.selection = m }
                    }
                    if !advice.isEmpty { AdviceCard(items: advice, perform: perform) }
                }
                .padding(.bottom, 8)
            }
        } footer: {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(chosen.count) adım yapılacak").font(.system(size: 15, weight: .semibold))
                Text(footnote(chosen)).font(.system(size: 11)).foregroundStyle(.white.opacity(0.55))
            }
            Spacer()
            PillButton(title: "Bakımı başlat", tint: module.tint, disabled: chosen.isEmpty) { start(chosen) }
        }
    }

    private func summary(_ m: Module, _ steps: [CareStep]) -> String {
        let on = steps.filter { $0.module == m && $0.isOn }.count
        switch m {
        case .cleanup: return cleanup.totalSelected > 0 ? "\(Fmt.bytes(cleanup.totalSelected)) temizlenecek" : "Temizlenecek dosya seçilmedi"
        case .protection:
            return on > 0 ? "\(on) adım yapılacak" : "Adım seçilmedi"
        default: return on > 0 ? "\(on) bakım yapılacak" : "Bakım seçilmedi"
        }
    }

    private func footnote(_ chosen: [CareStep]) -> String {
        chosen.contains { $0.adminCommand != nil } ? "Mac parolanız bir kez sorulacak." : "Parola gerekmiyor."
    }

    private func start(_ chosen: [CareStep]) {
        guard chosen.contains(where: { $0.kind == .junk("trash") }) else { session.startCare(); return }
        switch Confirm.emptyTrash(size: cleanup.selectedTrashSize) {
        case .empty: session.startCare()
        case .keep: session.startCare(skipping: ["junk.trash"])
        case .cancel: break
        }
    }

    private func perform(_ a: CareAdvice) {
        switch a.action {
        case .open(let m): model.selection = m
        case .settings(let url): if let u = URL(string: url) { NSWorkspace.shared.open(u) }
        case .access: access.showGuide = true
        }
    }
}

// MARK: - Plan pieces

private struct ModuleBadge: View {
    let module: Module
    var size: CGFloat = 38
    var body: some View {
        RoundedRectangle(cornerRadius: size * 0.27, style: .continuous)
            .fill(LinearGradient(colors: [module.tint, module.tint.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing))
            .overlay(Image(systemName: module.icon).font(.system(size: size * 0.42, weight: .semibold)).foregroundStyle(.white))
            .frame(width: size, height: size)
    }
}

private struct PlanGroup: View {
    let module: Module
    let summary: String
    let steps: [CareStep]
    let toggle: (CareStep) -> Void
    let open: () -> Void

    var body: some View {
        let main = steps.filter { !$0.optional }, extra = steps.filter(\.optional)
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    ModuleBadge(module: module)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(module.title).font(.system(size: 15, weight: .bold))
                        Text(summary).font(.system(size: 12)).foregroundStyle(module.tint)
                    }
                    Spacer()
                    GhostButton(title: "Ayrıntılar", small: true, action: open)
                }
                ForEach(main) { PlanRow(step: $0, toggle: toggle) }
                if !extra.isEmpty {
                    Text("İsteğe bağlı").font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.5)).padding(.top, 4)
                    ForEach(extra) { PlanRow(step: $0, toggle: toggle) }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private struct PlanRow: View {
    let step: CareStep
    let toggle: (CareStep) -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CheckBox(isOn: step.isOn, tint: step.module.tint) { toggle(step) }.padding(.top, 1)
                .accessibilityLabel(step.title)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(step.title).font(.system(size: 13, weight: .semibold)).lineLimit(1).truncationMode(.middle)
                    if step.adminCommand != nil {
                        Image(systemName: "key.fill").font(.system(size: 9)).foregroundStyle(.white.opacity(0.45))
                            .help("Mac parolanız gerekir")
                    }
                }
                Text(step.why).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            if let amount = step.amount {
                Text(amount).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white.opacity(step.isOn ? 0.95 : 0.45))
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { toggle(step) }
    }
}

private struct AdviceCard: View {
    let items: [CareAdvice]
    let perform: (CareAdvice) -> Void

    var body: some View {
        GlassCard {
            VStack(alignment: .leading, spacing: 12) {
                Text("Sizin yapmanız gerekenler").font(.system(size: 15, weight: .bold))
                ForEach(items) { a in
                    HStack(spacing: 12) {
                        Image(systemName: a.icon).font(.system(size: 15, weight: .semibold)).frame(width: 24)
                            .foregroundStyle(Color(hex: 0xFFBE4D))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(a.title).font(.system(size: 13, weight: .semibold))
                            Text(a.detail).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 12)
                        GhostButton(title: a.button, small: true) { perform(a) }
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

// MARK: - Live stage

/// The animated emblem: the module being worked on, with overall progress around it.
struct CareOrb: View {
    let module: Module
    let icon: String
    let progress: Double
    var size: CGFloat = 220
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var animate = false

    var body: some View {
        let tint = module.tint
        ZStack {
            Circle().fill(tint.opacity(0.32)).frame(width: size * 0.8).blur(radius: size * 0.2)
            if !reduceMotion {
                ForEach(0..<3, id: \.self) { i in
                    Circle().stroke(tint.opacity(0.5), lineWidth: 1.5)
                        .frame(width: size * 0.56)
                        .scaleEffect(animate ? 1.75 : 1)
                        .opacity(animate ? 0 : 0.8)
                        .animation(.easeOut(duration: 2.7).repeatForever(autoreverses: false).delay(Double(i) * 0.9), value: animate)
                }
                Circle().trim(from: 0, to: 0.22)
                    .stroke(AngularGradient(colors: [tint.opacity(0), tint], center: .center), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                    .frame(width: size * 0.72)
                    .rotationEffect(.degrees(animate ? 360 : 0))
                    .animation(.linear(duration: 2.2).repeatForever(autoreverses: false), value: animate)
            }
            Circle().stroke(.white.opacity(0.1), lineWidth: 8).frame(width: size * 0.86)
            Circle().trim(from: 0, to: max(0.004, min(1, progress)))
                .stroke(tint, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: size * 0.86)
                .shadow(color: tint.opacity(0.6), radius: 8)
                .animation(.spring(response: 0.7, dampingFraction: 0.85), value: progress)
            Circle()
                .fill(LinearGradient(colors: [.white.opacity(0.9), tint, tint.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay(Circle().strokeBorder(.white.opacity(0.55), lineWidth: 1.5))
                .frame(width: size * 0.5)
                .shadow(color: tint.opacity(0.6), radius: size * 0.1, y: 6)
            Image(systemName: icon)
                .font(.system(size: size * 0.18, weight: .bold)).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.3), radius: 5, y: 2)
                .contentTransition(.symbolEffect(.replace))
                .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion)
        }
        .frame(width: size, height: size)
        .animation(.easeInOut(duration: 0.5), value: module)
        .animation(.easeInOut(duration: 0.35), value: icon)
        .onAppear { animate = true }
        .accessibilityHidden(true)
    }
}

/// Left half of the scan and run screens: what is happening now, in one sentence.
private struct NowPanel: View {
    let module: Module
    let icon: String
    let progress: Double
    let title: String
    let why: String
    let ticker: String

    var body: some View {
        VStack(spacing: 18) {
            CareOrb(module: module, icon: icon, progress: progress)
            VStack(spacing: 8) {
                Text(module.title).font(.system(size: 12, weight: .bold)).foregroundStyle(module.tint)
                Text(title).font(.system(size: 21, weight: .bold)).multilineTextAlignment(.center)
                Text(why).font(.system(size: 13)).foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center).lineSpacing(2)
            }
            .fixedSize(horizontal: false, vertical: true)
            .id(title)
            .transition(.asymmetric(insertion: .offset(y: 14).combined(with: .opacity), removal: .offset(y: -14).combined(with: .opacity)))
            Text(ticker.isEmpty ? " " : ticker)
                .font(.system(size: 11)).foregroundStyle(.white.opacity(0.5))
                .lineLimit(1).truncationMode(.middle)
                .padding(.horizontal, 12).frame(height: 24)
                .background(Capsule().fill(.white.opacity(ticker.isEmpty ? 0 : 0.07)))
        }
        .animation(.spring(response: 0.5, dampingFraction: 0.85), value: title)
        .frame(width: 320)
    }
}

private struct StateIcon: View {
    let state: CareStep.State
    let icon: String
    let tint: Color

    var body: some View {
        ZStack {
            Circle().fill(fill)
            switch state {
            case .running:
                SpinnerRing(tint: tint, size: 28, lineWidth: 2.5)
                Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(tint)
            case .waiting: Image(systemName: icon).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.45))
            case .done: symbol("checkmark", .black.opacity(0.8))
            case .skipped: symbol("minus", .white.opacity(0.8))
            case .failed: symbol("exclamationmark", .black.opacity(0.8))
            }
        }
        .frame(width: 28, height: 28)
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: state)
    }

    private func symbol(_ name: String, _ color: Color) -> some View {
        Image(systemName: name).font(.system(size: 12, weight: .heavy)).foregroundStyle(color)
            .transition(.scale(scale: 0.2).combined(with: .opacity))
    }

    private var fill: Color {
        switch state {
        case .waiting: return .white.opacity(0.08)
        case .running: return tint.opacity(0.15)
        case .done: return tint
        case .skipped: return .white.opacity(0.2)
        case .failed: return Color(hex: 0xFF9A76)
        }
    }

    var label: String {
        switch state {
        case .waiting: return "Sırada"
        case .running: return "Yapılıyor"
        case .done: return "Tamamlandı"
        case .skipped: return "Atlandı"
        case .failed: return "Tamamlanamadı"
        }
    }
}

private struct CareScanView: View {
    @EnvironmentObject var session: SmartCareSession
    @EnvironmentObject var cleanup: CleanupEngine
    @EnvironmentObject var protection: ProtectionEngine
    @EnvironmentObject var apps: AppsEngine

    var body: some View {
        let stages = SmartCareSession.scanStages
        let now = stages[min(session.stage, stages.count - 1)]
        HStack(spacing: 36) {
            NowPanel(module: now.module, icon: now.module.icon, progress: progress, title: now.title, why: now.why, ticker: session.scanStatus)
            VStack(alignment: .leading, spacing: 10) {
                ForEach(Array(stages.enumerated()), id: \.offset) { i, s in
                    let state: CareStep.State = i < session.stage ? .done : (i == session.stage ? .running : .waiting)
                    HStack(spacing: 12) {
                        StateIcon(state: state, icon: s.module.icon, tint: s.module.tint)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.module.title).font(.system(size: 14, weight: .semibold))
                            Text(found(i)).font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                        }
                        Spacer()
                    }
                    .padding(12)
                    .background(RowBackground(highlighted: state == .running))
                    .opacity(state == .waiting ? 0.6 : 1)
                }
            }
            .frame(width: 330)
            .animation(.spring(response: 0.45, dampingFraction: 0.8), value: session.stage)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var progress: Double {
        let part: Double
        switch session.stage {
        case 0: part = cleanup.progress
        case 1: part = protection.progress
        case 3: part = apps.progress
        default: part = 0
        }
        return min(1, (Double(session.stage) + part) / Double(SmartCareSession.scanStages.count))
    }

    private func found(_ i: Int) -> String {
        guard i < session.stage else { return i == session.stage ? "Bakılıyor…" : "Sırada" }
        switch i {
        case 0: return "\(Fmt.bytes(cleanup.totalFound)) gereksiz dosya bulundu"
        case 1: return protection.issueCount == 0 ? "Sorun bulunamadı" : "\(protection.issueCount) konu bulundu"
        case 2: return "Bakım listesi hazır"
        default: return apps.updates.isEmpty ? "Uygulamalar güncel" : "\(apps.updates.count) güncelleme var"
        }
    }
}

private struct CareRunView: View {
    @EnvironmentObject var session: SmartCareSession

    var body: some View {
        let step = session.current
        VStack(spacing: 0) {
            HStack(spacing: 36) {
                VStack(spacing: 16) {
                    NowPanel(module: step?.module ?? .smartCare,
                             icon: session.awaitingPassword ? "key.fill" : (step?.icon ?? "checkmark"),
                             progress: session.progress,
                             title: session.awaitingPassword ? "Parolanız bekleniyor" : (step?.doing ?? "Sonuçlar denetleniyor"),
                             why: session.awaitingPassword
                                ? "Sıradaki adımlar sistem ayarlarına dokunduğu için macOS Mac parolanızı ister. Yalnızca bir kez sorulur; Ferah parolanızı görmez."
                                : (step?.why ?? "Yapılan değişikliklerin yerinde olup olmadığına bakılıyor."),
                             ticker: session.ticker)
                    VStack(spacing: 0) {
                        Text(Fmt.bytes(session.freed)).font(.system(size: 26, weight: .bold, design: .rounded))
                            .contentTransition(.numericText())
                            .animation(.easeOut(duration: 0.3), value: session.freed)
                        Text("boşaltıldı").font(.system(size: 12)).foregroundStyle(.white.opacity(0.55))
                    }
                }
                ScrollViewReader { proxy in
                    ScrollView {
                        StepList(steps: session.run, live: true).padding(.vertical, 24)
                    }
                    .scrollIndicators(.never)
                    .frame(width: 350)
                    .onChange(of: session.currentID) { _, id in
                        withAnimation(.easeInOut(duration: 0.45)) { proxy.scrollTo(id, anchor: .center) }
                    }
                }
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 14) {
                Text("\(session.finishedCount) / \(session.run.count) adım tamamlandı").font(.system(size: 12)).foregroundStyle(.white.opacity(0.6))
                Bar(value: session.progress, tint: step?.module.tint ?? .ferahMint)
                GhostButton(title: session.stopping ? "Bu adımdan sonra duracak" : "Durdur", icon: "stop.fill") { session.stop() }
                    .disabled(session.stopping)
            }
            .padding(.horizontal, 28).padding(.vertical, 18)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

private struct StepList: View {
    let steps: [CareStep]
    let live: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach([Module.cleanup, .protection, .performance]) { m in
                let own = steps.filter { $0.module == m }
                if !own.isEmpty {
                    HStack(spacing: 8) {
                        ModuleBadge(module: m, size: 22)
                        Text(m.title).font(.system(size: 13, weight: .bold))
                        Spacer()
                        Text("\(own.filter { $0.state == .done }.count)/\(own.count)")
                            .font(.system(size: 11, weight: .semibold)).foregroundStyle(m.tint)
                            .contentTransition(.numericText())
                    }
                    .padding(.top, 8)
                    ForEach(own) { row($0) }
                }
            }
        }
        .animation(.spring(response: 0.45, dampingFraction: 0.8), value: steps)
    }

    private func row(_ s: CareStep) -> some View {
        let icon = StateIcon(state: s.state, icon: s.icon, tint: s.module.tint)
        return HStack(alignment: live ? .center : .top, spacing: 12) {
            icon
            VStack(alignment: .leading, spacing: 2) {
                Text(s.title).font(.system(size: 13, weight: .semibold)).lineLimit(live ? 1 : 2).truncationMode(.middle)
                if !live { Text(s.why).font(.system(size: 11)).foregroundStyle(.white.opacity(0.5)).fixedSize(horizontal: false, vertical: true) }
                if live || s.state != .done || s.kind.hasFindings {
                    Text(s.result ?? icon.label).font(.system(size: 11, weight: live ? .regular : .semibold))
                        .foregroundStyle(s.state == .failed ? Color(hex: 0xFFB59B) : (s.state == .done ? s.module.tint : .white.opacity(0.5)))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RowBackground(highlighted: s.state == .running).opacity(!live || s.state == .running ? 1 : 0.5))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(s.module.tint.opacity(s.state == .running ? 0.6 : 0)))
        .opacity(live && s.state == .waiting ? 0.6 : 1)
        .id(s.id)
        .accessibilityElement(children: .combine)
    }
}

private extension CareStep.Kind {
    /// The result says more than "done".
    var hasFindings: Bool {
        switch self {
        case .junk, .audit: return true
        default: return false
        }
    }
}

// MARK: - Summary

private struct CareDoneView: View {
    @EnvironmentObject var session: SmartCareSession
    @EnvironmentObject var protection: ProtectionEngine
    @EnvironmentObject var apps: AppsEngine
    @EnvironmentObject var access: AccessModel
    let open: (CareAdvice) -> Void
    @State private var appear = false

    var body: some View {
        let done = session.run.filter { $0.state == .done }.count
        let rest = session.run.count - done
        let advice = session.advice()
        VStack(spacing: 0) {
            ScrollView {
                VStack(spacing: 18) {
                    ZStack {
                        Circle().fill(Color.ferahMint.opacity(0.14)).frame(width: 120, height: 120)
                        Circle().fill(LinearGradient(colors: [.ferahMint, .ferahMint.opacity(0.6)], startPoint: .top, endPoint: .bottom))
                            .frame(width: 76, height: 76).shadow(color: .ferahMint.opacity(0.6), radius: 20)
                        Image(systemName: "checkmark").font(.system(size: 34, weight: .bold)).foregroundStyle(.white)
                    }
                    .scaleEffect(appear ? 1 : 0.5).opacity(appear ? 1 : 0)
                    .padding(.top, 36)
                    VStack(spacing: 6) {
                        Text(rest == 0 ? "Bakım tamamlandı" : "Bakım bitti, \(rest) adım yapılamadı").font(.system(size: 26, weight: .bold))
                        Text(headline(done)).font(.system(size: 14)).foregroundStyle(.white.opacity(0.7)).multilineTextAlignment(.center)
                    }
                    GlassCard {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Neler yapıldı?").font(.system(size: 15, weight: .bold))
                            StepList(steps: session.run, live: false)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    if !advice.isEmpty { AdviceCard(items: advice, perform: open) }
                }
                .padding(.horizontal, 28)
                .padding(.bottom, 12)
            }
            PillButton(title: "Tamam", tint: .ferahMint) { session.reset() }.padding(.vertical, 18)
        }
        .foregroundStyle(.white)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .onAppear { withAnimation(.spring(response: 0.55, dampingFraction: 0.6).delay(0.1)) { appear = true } }
    }

    private func headline(_ done: Int) -> String {
        var parts: [String] = []
        if session.freed > 0 { parts.append("\(Fmt.bytes(session.freed)) yer açıldı") }
        if session.movedToTrash > 0 { parts.append("\(Fmt.bytes(session.movedToTrash)) Çöp Kutusu'na taşındı") }
        parts.append("\(done) adım tamamlandı")
        return parts.joined(separator: ", ") + "."
    }
}
