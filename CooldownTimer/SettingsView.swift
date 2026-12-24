import AppKit
import SwiftUI
import UniformTypeIdentifiers

enum SettingsPageScale: Int, CaseIterable, Identifiable {
    case standard = 100, comfortable = 115, large = 130, extraLarge = 145

    static let storageKey = "settingsPageScale"
    var id: Int { rawValue }
    var factor: CGFloat { CGFloat(rawValue) / 100 }
    var label: String {
        switch self {
        case .standard: "標準"
        case .comfortable: "舒適"
        case .large: "放大"
        case .extraLarge: "特大"
        }
    }
}

private struct SettingsScaleLayout: Layout {
    let factor: CGFloat

    private func unscaled(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width.map { $0 / factor },
                         height: proposal.height.map { $0 / factor })
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let size = content.sizeThatFits(unscaled(proposal))
        return CGSize(width: size.width * factor, height: size.height * factor)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, anchor: .topLeading, proposal: unscaled(proposal))
    }
}

private extension View {
    func settingsPageScale(_ scale: SettingsPageScale) -> some View {
        // Measure the scaled footprint so scroll views and compact layout use the visible bounds.
        SettingsScaleLayout(factor: scale.factor) {
            scaleEffect(scale.factor, anchor: .topLeading)
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var skillManager: SkillManager
    @EnvironmentObject private var updates: AppUpdates
    @Binding var uiScale: Double
    @AppStorage(SettingsPageScale.storageKey) private var pageScale = SettingsPageScale.standard
    @AppStorage(SkillManager.voiceVolumeKey) private var voiceVolume = 1.0
    @AppStorage(VoiceAlertSpeed.storageKey) private var voiceSpeed = VoiceAlertSpeed.standard
    @AppStorage(AlertVoice.storageKey) private var voice = AlertVoice.xiaoxiao
    @AppStorage(SkillManager.countdownToneKey) private var countdownTone = CountdownTone.soft
    @AppStorage(SkillManager.countdownToneSecondsKey) private var countdownSeconds = CountdownTone.defaultSeconds
    @AppStorage(SkillManager.countdownToneVolumeKey) private var countdownToneVolume = CountdownTone.defaultVolume
    @AppStorage(SkillManager.foregroundOnlyKey) private var foregroundOnly = false
    @AppStorage("globalShortcutsEnabled") private var globalShortcutsEnabled = true
    @AppStorage(SkillManager.gameBundleKey) private var gameBundle = ""
    @AppStorage(SkillManager.gameNameKey) private var gameName = ""
    @State private var runningGames: [GameOption] = []

    private struct GameOption: Identifiable {
        let id: String
        let name: String
    }
    
    @StateObject private var inputMonitor = KeyMonitor()
    
    @State private var page = SettingsPage.timers
    @State private var selectedSkillID: UUID?
    @State private var showsCompactDetail = false
    @State private var dropTarget: UUID?
    @State private var showsNewSkill = false
    @State private var confirmsVoicePackRemoval = false

    private enum SettingsPage: Hashable {
        case timers, sound, window, backup
    }
    
    @State private var editingSkillId: UUID? = nil
    @State private var iconTarget: UUID?
    @State private var isChoosingIcon = false
    @State private var showsIconError = false
    @State private var voiceAlertSkill: Skill?
    @State private var pendingImport: PendingImport?
    @State private var confirmsImport = false
    @State private var backupNotice: BackupNotice?
    @State private var profileEdit: ProfileEdit?
    @State private var profileToDelete: TimerProfile?
    @State private var confirmsProfileDeletion = false

    private enum ProfileEdit: Identifiable {
        case create, rename(TimerProfile), copy(TimerProfile)

        var id: String { title }
        var title: String {
            switch self {
            case .create: "新增配置"
            case .rename: "重新命名"
            case .copy: "複製配置"
            }
        }
        var initialName: String {
            switch self {
            case .create: ""
            case .rename(let profile): profile.name
            case .copy(let profile): String(profile.name.prefix(21)) + " 副本"
            }
        }
    }

    private struct PendingImport {
        let filename: String
        let backup: SettingsBackup
    }

    private struct BackupNotice {
        let title: String
        let message: String
    }
    
    var body: some View {
        GeometryReader { geometry in
            let compact = geometry.size.width < 790
            HStack(spacing: 0) {
                sidebar
                    .frame(width: compact ? 138 : 170)
                Divider()
                switch page {
                case .timers:
                    if skillManager.needsStarterChoice {
                        ScrollView { starterControls.padding(22) }
                    } else {
                        timerWorkspace(compact: compact)
                    }
                case .sound:
                    commonPage("聲音") { soundControls }
                case .window:
                    commonPage("浮窗與快捷鍵") { windowControls }
                case .backup:
                    commonPage("備份與更新") { backupControls }
                }
            }
        }
        .settingsPageScale(pageScale)
        .frame(minWidth: 540, minHeight: 420)
        .onAppear { reconcileSelection() }
        .sheet(isPresented: $showsNewSkill, onDismiss: {
            skillManager.isEditingVoiceAlerts = false
        }) {
            NewSkillEditor(shortcutTargets: skillManager.shortcutTargets(for:)) { skill in
                skillManager.addSkill(skill)
                selectSkill(skill.id)
            }
            .settingsPageScale(pageScale)
        }
        .sheet(item: $profileEdit, onDismiss: {
            skillManager.isEditingVoiceAlerts = false
        }) { edit in
            ProfileNameEditor(title: edit.title, initialName: edit.initialName) { name in
                switch edit {
                case .create: skillManager.createProfile(name: name)
                case .rename(let profile): skillManager.renameProfile(profile.id, to: name)
                case .copy(let profile):
                    guard skillManager.activeProfileID == profile.id else { return }
                    skillManager.createProfile(name: name, copyCurrent: true)
                }
            }
            .settingsPageScale(pageScale)
        }
        .sheet(item: $voiceAlertSkill, onDismiss: {
            skillManager.isEditingVoiceAlerts = false
        }) { skill in
            VoiceAlertSettings(skill: skill)
                .environmentObject(skillManager)
                .settingsPageScale(pageScale)
        }
        .fileImporter(isPresented: $isChoosingIcon, allowedContentTypes: [.image]) { result in
            do {
                let data = try SkillIconImport.thumbnailData(from: result.get())
                if let iconTarget {
                    skillManager.setIcon(data, for: iconTarget)
                }
            } catch {
                showsIconError = true
            }
        }
        .alert("無法匯入圖示", isPresented: $showsIconError) {
            Button("好", role: .cancel) {}
        } message: {
            Text("請選擇可開啟的圖片，例如 PNG 或 JPG。")
        }
        .alert("覆蓋目前設定？", isPresented: $confirmsImport, presenting: pendingImport) { incoming in
            Button("取消", role: .cancel) { pendingImport = nil }
            Button("覆蓋匯入", role: .destructive) {
                skillManager.restoreSkills(from: incoming.backup)
                selectedSkillID = nil
                reconcileSelection()
                pendingImport = nil
            }
        } message: { incoming in
            let volumeSettings = incoming.backup.countdownToneVolume == nil ? "語音音量" : "語音音量、倒數音音量"
            Text("「\(incoming.filename)」包含 \(incoming.backup.profiles.count) 套配置、共 \(incoming.backup.timerCount) 個計時器，將取代目前所有配置、\(volumeSettings)和介面縮放。正在進行的倒數也會停止。")
        }
        .alert("刪除配置？", isPresented: $confirmsProfileDeletion, presenting: profileToDelete) { profile in
            Button("取消", role: .cancel) {}
            Button("刪除", role: .destructive) { skillManager.deleteProfile(profile.id) }
        } message: { profile in
            Text("「\(profile.name)」和其中的計時器將被刪除。")
        }
        .alert(backupNotice?.title ?? "", isPresented: Binding(
            get: { backupNotice != nil },
            set: { if !$0 { backupNotice = nil } }
        ), presenting: backupNotice) { _ in
            Button("好", role: .cancel) {}
        } message: { notice in
            Text(notice.message)
        }
        .onChange(of: inputMonitor.lastKeyEvent) { event in
            guard !event.key.isEmpty else { return }
            
            guard let id = editingSkillId else { return }
            if let index = skillManager.skills.firstIndex(where: { $0.id == id }) {
                skillManager.skills[index].key = event.key
                skillManager.save()
            }
            stopRecordingKey()
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in stopRecordingKey() }
        .onChange(of: uiScale) { _ in skillManager.backUpSettings() }
        .onChange(of: voiceVolume) { _ in skillManager.backUpSettings() }
        .onChange(of: voice) { _ in skillManager.prepareVoiceAlerts() }
        .onChange(of: voiceSpeed) { _ in skillManager.prepareVoiceAlerts() }
        .onChange(of: countdownToneVolume) { _ in skillManager.backUpSettings() }
        .onChange(of: skillManager.activeProfileID) { _ in
            selectedSkillID = nil
            showsCompactDetail = false
            reconcileSelection()
        }
        .onChange(of: skillManager.skills.map(\.id)) { _ in reconcileSelection() }
        .onDisappear(perform: stopRecordingKey)
    }

    private func refreshRunningGames() {
        var seen: Set<String> = []
        runningGames = NSWorkspace.shared.runningApplications.compactMap { app in
            guard app.activationPolicy == .regular, !app.isTerminated,
                  let id = app.bundleIdentifier, id != Bundle.main.bundleIdentifier,
                  let name = app.localizedName, seen.insert(id).inserted else { return nil }
            return GameOption(id: id, name: name)
        }.sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    private var starterControls: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("建立第一套配置").font(.headline)
            HStack {
                Button("使用內建阿卡伊農") {
                    if !skillManager.useStarterProfile() {
                        backupNotice = BackupNotice(title: "無法載入阿卡伊農", message: "請改從空白開始，或匯入你的備份。")
                    }
                }
                .buttonStyle(.borderedProminent)
                Button("從空白開始") { skillManager.createProfile(name: "我的配置") }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 4) {
                sidebarHeading("配置")
                if skillManager.needsStarterChoice {
                    sidebarButton("開始使用", symbol: "square.stack", selected: page == .timers) {
                        navigate(.timers)
                    }
                }
                ForEach(skillManager.profiles) { profile in
                    profileRow(profile)
                }
                sidebarButton("新增配置", symbol: "plus", selected: false) {
                    navigate(.timers)
                    openProfileEditor(.create)
                }
                sidebarHeading("共用設定").padding(.top, 14)
                sidebarButton("聲音", symbol: "speaker.wave.2", selected: page == .sound) { navigate(.sound) }
                sidebarButton("浮窗與快捷鍵", symbol: "macwindow", selected: page == .window) { navigate(.window) }
                sidebarButton("備份與更新", symbol: "archivebox", selected: page == .backup) { navigate(.backup) }
            }
            .padding(12)
        }
        .background { Rectangle().fill(.bar).ignoresSafeArea() }
    }

    private func profileRow(_ profile: TimerProfile) -> some View {
        let index = skillManager.profiles.firstIndex { $0.id == profile.id } ?? 0
        let count = skillManager.profiles.count
        let prefix = "ArtaleCooltimer:profile:"
        return HStack(spacing: 2) {
            if count > 1 { dragHandle(prefix + profile.id.uuidString, width: 18) }
            sidebarButton(profile.name, symbol: "folder", selected: page == .timers && profile.id == skillManager.activeProfileID) {
                if page != .timers || profile.id != skillManager.activeProfileID { navigate(.timers) }
                skillManager.selectProfile(profile.id)
            }
        }
        .background(dropTarget == profile.id ? Color.accentColor.opacity(0.12) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { items, _ in
            dropTarget = nil
            guard let source = draggedID(items, prefix: prefix) else { return false }
            return skillManager.moveProfile(source, to: profile.id)
        } isTargeted: { updateDropTarget(profile.id, targeted: $0) }
        .contextMenu {
            Button("重新命名…") { openProfileEditor(.rename(profile)) }
            Button("上移") { moveProfileOneStep(profile.id, offset: -1) }.disabled(index == 0)
            Button("下移") { moveProfileOneStep(profile.id, offset: 1) }.disabled(index == count - 1)
        }
        .accessibilityAction(named: Text("上移")) { moveProfileOneStep(profile.id, offset: -1) }
        .accessibilityAction(named: Text("下移")) { moveProfileOneStep(profile.id, offset: 1) }
    }

    private func moveProfileOneStep(_ id: UUID, offset: Int) {
        guard let index = skillManager.profiles.firstIndex(where: { $0.id == id }),
              skillManager.profiles.indices.contains(index + offset) else { return }
        _ = skillManager.moveProfile(id, to: skillManager.profiles[index + offset].id)
    }

    private func sidebarHeading(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .accessibilityAddTraits(.isHeader)
            .padding(.leading, 6)
    }

    private func sidebarButton(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .lineLimit(2)
                .frame(maxWidth: .infinity, minHeight: 24, alignment: .leading)
                .padding(.horizontal, 6)
                .padding(.vertical, 3)
                .background(selected ? Color.accentColor.opacity(0.16) : Color.clear,
                            in: RoundedRectangle(cornerRadius: 6))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(selected ? Color.accentColor : Color.primary)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
        .help(title)
    }

    private func navigate(_ destination: SettingsPage) {
        stopRecordingKey()
        showsCompactDetail = false
        page = destination
    }

    private func selectSkill(_ id: UUID) {
        stopRecordingKey()
        selectedSkillID = id
        showsCompactDetail = true
    }

    private func reconcileSelection() {
        guard !skillManager.skills.contains(where: { $0.id == selectedSkillID }) else { return }
        stopRecordingKey()
        selectedSkillID = skillManager.skills.first?.id
        showsCompactDetail = false
    }

    private var selectedSkill: Skill? {
        skillManager.skills.first { $0.id == selectedSkillID }
    }

    @ViewBuilder
    private func timerWorkspace(compact: Bool) -> some View {
        if compact {
            if showsCompactDetail, let skill = selectedSkill {
                timerInspector(skill, compact: true)
            } else {
                timerList
            }
        } else {
            timerList
                .frame(minWidth: 255, idealWidth: 335, maxWidth: .infinity)
            Divider()
            if let skill = selectedSkill {
                timerInspector(skill, compact: false)
                    .frame(minWidth: 300, idealWidth: 342, maxWidth: 410)
            } else {
                Text("尚未選擇計時器")
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 300, idealWidth: 342, maxWidth: 410, maxHeight: .infinity)
            }
        }
    }

    private var timerList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(skillManager.profiles.first { $0.id == skillManager.activeProfileID }?.name ?? "計時器")
                        .font(.title2.weight(.semibold))
                        .lineLimit(2)
                        .accessibilityAddTraits(.isHeader)
                    Text("\(skillManager.skills.count) 個計時器")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 6)
                profileActions
            }
            .padding([.top, .horizontal], 16)
            .padding(.bottom, 12)

            if skillManager.skills.isEmpty {
                Spacer()
                Text("沒有計時器")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
                Spacer()
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(skillManager.skills) { skill in
                            reorderableRow(skill)
                            Divider()
                        }
                    }
                    .padding(.horizontal, 12)
                }
                .id(skillManager.activeProfileID)
            }

            Divider()
            Button {
                stopRecordingKey()
                skillManager.isEditingVoiceAlerts = true
                showsNewSkill = true
            } label: {
                Label("新增計時器", systemImage: "plus")
            }
            .buttonStyle(.borderedProminent)
            .padding(12)
        }
        .frame(maxHeight: .infinity)
    }

    private func timerRow(_ skill: Skill) -> some View {
        let selected = skill.id == selectedSkillID
        return Button { selectSkill(skill.id) } label: {
            HStack(spacing: 8) {
                if let data = skill.iconData {
                    SkillIcon(data: data, size: 26, cornerRadius: 4).equatable()
                } else {
                    Image(systemName: "timer")
                        .foregroundStyle(.secondary)
                        .frame(width: 26, height: 26)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(skill.name).lineLimit(2)
                    let status = timerSummary(skill)
                    if !status.isEmpty {
                        Text(status).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 4)
                Text(skill.key.isEmpty ? "—" : skill.key)
                    .font(.system(.caption, design: .monospaced).weight(.medium))
                    .lineLimit(1)
                    .padding(.horizontal, 4)
                    .padding(.vertical, 2)
                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 4))
                    .accessibilityLabel(skill.key.isEmpty ? "未設定快捷鍵" : skill.key)
                Text(skill.cooldown.formatted(.number.precision(.fractionLength(0...2))) + " 秒")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .contentShape(Rectangle())
            .background(selected ? Color.accentColor.opacity(0.14) : Color.clear,
                        in: RoundedRectangle(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    private func reorderableRow(_ skill: Skill) -> some View {
        let index = skillManager.skills.firstIndex { $0.id == skill.id } ?? 0
        let profile = skillManager.activeProfileID
        let dragPrefix = "ArtaleCooltimer:" + (profile?.uuidString ?? "") + ":"
        return HStack(spacing: 3) {
            dragHandle(dragPrefix + skill.id.uuidString, width: 24)
            timerRow(skill)
            timerEnableSwitch(skill)
        }
        .background(dropTarget == skill.id ? Color.accentColor.opacity(0.12) : Color.clear,
                    in: RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .dropDestination(for: String.self) { items, _ in
            dropTarget = nil
            guard skillManager.activeProfileID == profile, let source = draggedID(items, prefix: dragPrefix) else { return false }
            return skillManager.moveTimer(source, to: skill.id)
        } isTargeted: { updateDropTarget(skill.id, targeted: $0) }
        .contextMenu {
            Button("上移") { moveOneStep(skill.id, offset: -1) }
                .disabled(index == 0)
            Button("下移") { moveOneStep(skill.id, offset: 1) }
                .disabled(index == skillManager.skills.count - 1)
        }
        .accessibilityAction(named: Text("上移")) { moveOneStep(skill.id, offset: -1) }
        .accessibilityAction(named: Text("下移")) { moveOneStep(skill.id, offset: 1) }
    }

    private func timerEnableSwitch(_ skill: Skill) -> some View {
        let enabled = skill.isEnabled
        let action = enabled ? "停用" : "重新啟用"
        return Button {
            skillManager.setTimerEnabled(!enabled, id: skill.id)
        } label: {
            Capsule()
                .strokeBorder(lineWidth: 1.5)
                .frame(width: 22, height: 12)
                .overlay(alignment: enabled ? .trailing : .leading) {
                    Circle()
                        .frame(width: 6, height: 6)
                        .padding(.horizontal, 4)
                }
                .foregroundStyle(enabled ? Color.green : Color.orange)
                .frame(width: 32, height: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(action + skill.name)
        .accessibilityLabel(action + skill.name)
        .accessibilityValue(enabled ? "已啟用" : "已停用")
    }

    private func dragHandle(_ payload: String, width: CGFloat) -> some View {
        Image(systemName: "line.3.horizontal")
            .foregroundStyle(.secondary)
            .frame(width: width, height: 30)
            .contentShape(Rectangle())
            .draggable(payload)
            .help("拖曳以調整順序")
            .accessibilityLabel("拖曳排序")
    }

    private func draggedID(_ items: [String], prefix: String) -> UUID? {
        guard let item = items.first, item.hasPrefix(prefix) else { return nil }
        return UUID(uuidString: String(item.dropFirst(prefix.count)))
    }

    private func updateDropTarget(_ id: UUID, targeted: Bool) {
        if targeted { dropTarget = id }
        else if dropTarget == id { dropTarget = nil }
    }

    private func moveOneStep(_ id: UUID, offset: Int) {
        guard let index = skillManager.skills.firstIndex(where: { $0.id == id }),
              skillManager.skills.indices.contains(index + offset) else { return }
        _ = skillManager.moveTimer(id, to: skillManager.skills[index + offset].id)
    }

    private func timerSummary(_ skill: Skill) -> String {
        var labels: [String] = []
        if !skill.isEnabled { labels.append("已停用") }
        if skill.voiceAlertsEnabled { labels.append("語音") }
        if skill.endMode == .reminder { labels.append("等確認") }
        if skill.endMode == .repeatCountdown { labels.append("循環") }
        return labels.joined(separator: " · ")
    }

    @ViewBuilder
    private var profileActions: some View {
        if let current = skillManager.profiles.first(where: { $0.id == skillManager.activeProfileID }) {
            Menu {
                Button("重新命名…") { openProfileEditor(.rename(current)) }
                Button("複製這套…") { openProfileEditor(.copy(current)) }
                Button("刪除配置…", role: .destructive) {
                    profileToDelete = current
                    confirmsProfileDeletion = true
                }
                .disabled(skillManager.profiles.count == 1)
            } label: {
                Image(systemName: "ellipsis")
            }
            .menuIndicator(.hidden)
            .fixedSize()
            .help("配置選項")
            .accessibilityLabel("配置選項")
        }
    }

    private func setting<Value>(_ skill: Skill, _ field: WritableKeyPath<Skill, Value>) -> Binding<Value> {
        Binding(
            get: { (skillManager.skills.first { $0.id == skill.id } ?? skill)[keyPath: field] },
            set: { value in
                guard let index = skillManager.skills.firstIndex(where: { $0.id == skill.id }) else { return }
                if let seconds = value as? Double, !seconds.isFinite || seconds < 0 { return }
                skillManager.skills[index][keyPath: field] = value
                skillManager.save()
            }
        )
    }

    private func timerInspector(_ skill: Skill, compact: Bool) -> some View {
        let awaitsShortcut = skill.isAwaitingShortcut && !skill.key.isEmpty
        let runRestriction = !skill.isEnabled ? "重新啟用後可試跑" : awaitsShortcut ? "請按原快捷鍵確認" : nil
        return ScrollView {
            VStack(alignment: .leading, spacing: 13) {
                if compact {
                    Button {
                        stopRecordingKey()
                        showsCompactDetail = false
                    } label: {
                        Label("返回清單", systemImage: "chevron.left")
                    }
                }
                HStack(spacing: 10) {
                    iconMenu(data: skill.iconData, skillID: skill.id)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("計時器設定").font(.caption).foregroundStyle(.secondary)
                        ViewThatFits(in: .horizontal) {
                            HStack(spacing: 8) {
                                inspectorTitle(skill)
                                if !skill.isEnabled { disabledTimerBadge }
                            }
                            VStack(alignment: .leading, spacing: 4) {
                                inspectorTitle(skill)
                                if !skill.isEnabled { disabledTimerBadge }
                            }
                        }
                    }
                }
                SkillIconSpecs()

                VStack(alignment: .leading, spacing: 4) {
                    Text("名稱").font(.callout.weight(.medium))
                    TextField("名稱", text: setting(skill, \.name)).labelsHidden()
                }
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("時間（秒）").font(.callout.weight(.medium))
                        TextField("時間（秒）", value: setting(skill, \.cooldown), format: .number)
                            .labelsHidden()
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("快捷鍵").font(.callout.weight(.medium))
                        HStack(spacing: 5) {
                            Button(editingSkillId == skill.id ? "取消錄製" : skill.key.isEmpty ? "錄製" : skill.key) {
                                if editingSkillId == skill.id {
                                    stopRecordingKey()
                                } else {
                                    editingSkillId = skill.id
                                    skillManager.isEditingVoiceAlerts = true
                                    inputMonitor.startRecording()
                                }
                            }
                            .help(editingSkillId == skill.id ? "取消錄製快捷鍵" : "錄製快捷鍵")
                            if !skill.key.isEmpty && editingSkillId != skill.id {
                                Button {
                                    setting(skill, \.key).wrappedValue = ""
                                } label: {
                                    Image(systemName: "xmark.circle")
                                }
                                .help("清除快捷鍵")
                                .accessibilityLabel("清除快捷鍵")
                            }
                        }
                    }
                    .frame(minWidth: 95, alignment: .leading)
                }
                if editingSkillId == skill.id {
                    Text("請按下要使用的快捷鍵").font(.caption).foregroundStyle(.secondary)
                } else {
                    ShortcutSharingHint(key: skill.key,
                                        targets: skillManager.shortcutTargets(for: skill.key).map(\.name),
                                        selectedIsDisabled: !skill.isEnabled)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("備註").font(.callout.weight(.medium))
                    noteField(text: setting(skill, \.note))
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("時間到時").font(.callout.weight(.medium))
                    Picker("時間到時", selection: setting(skill, \.endMode)) {
                        Text("回到就緒").tag(Skill.EndMode.ready)
                        Text("再跑一次").tag(Skill.EndMode.repeatCountdown)
                        Text("等待確認").tag(Skill.EndMode.reminder)
                    }
                    .labelsHidden()
                    if skill.isEnabled && skill.endMode == .reminder {
                        Text(reminderConfirmationHint(for: skill))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                Divider()
                Toggle("語音提醒", isOn: setting(skill, \.voiceAlertsEnabled))
                Button {
                    stopRecordingKey()
                    skillManager.isEditingVoiceAlerts = true
                    voiceAlertSkill = skill
                } label: {
                    Label("語音時間與文案…", systemImage: "gearshape")
                }
                Divider()
                HStack {
                    Button {
                        if skill.isAwaitingShortcut && skill.key.isEmpty {
                            skillManager.startWithoutShortcut(id: skill.id)
                        } else {
                            skillManager.testCountdown(id: skill.id)
                        }
                    } label: {
                        Label(skill.isAwaitingShortcut && skill.key.isEmpty ? "確認並重新倒數" : "試跑",
                              systemImage: "play.fill")
                    }
                    .disabled(runRestriction != nil)
                    .help(runRestriction ?? "立即啟動此計時器")
                    Spacer()
                    Button(role: .destructive) {
                        stopRecordingKey()
                        if let index = skillManager.skills.firstIndex(where: { $0.id == skill.id }) {
                            skillManager.removeSkill(at: index)
                            reconcileSelection()
                        }
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help("刪除此計時器")
                    .accessibilityLabel("刪除\(skill.name)")
                }
                if let runRestriction {
                    Text(runRestriction)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .textFieldStyle(.roundedBorder)
            .padding(16)
        }
        .id(skill.id)
    }

    private func inspectorTitle(_ skill: Skill) -> some View {
        Text(skill.name.isEmpty ? "未命名" : skill.name)
            .font(.title3.weight(.semibold))
            .accessibilityAddTraits(.isHeader)
    }

    private var disabledTimerBadge: some View {
        Text("已停用")
            .font(.caption.weight(.medium))
            .foregroundStyle(.primary)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.orange.opacity(0.18), in: RoundedRectangle(cornerRadius: 4))
            .fixedSize()
    }

    private func reminderConfirmationHint(for skill: Skill) -> String {
        if !skill.key.isEmpty { return "時間到後，按「\(skill.key)」重新倒數。" }
        return "時間到後，可在浮窗確認並重新倒數。"
    }

    private func commonPage<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(title).font(.title2.weight(.semibold)).accessibilityAddTraits(.isHeader)
                    Text("適用於所有配置").font(.caption).foregroundStyle(.secondary)
                }
                Divider()
                content()
            }
            .frame(maxWidth: 590, alignment: .leading)
            .padding(22)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(page)
    }

    private var soundControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            Picker("提醒人聲", selection: $voice) {
                ForEach(AlertVoice.allCases) { option in
                    Text(option.title).tag(option)
                }
            }
            if let step = skillManager.voicePackInstallStep {
                VStack(alignment: .leading, spacing: 5) {
                    ProgressView("步驟 \(step.rawValue + 1)／\(VoicePackInstallStep.allCases.count)：\(step.title)…")
                        .controlSize(.small)
                    Text("安裝完成前仍可使用 macOS 內建女聲。")
                        .font(.caption).foregroundStyle(.secondary)
                }
            } else if skillManager.isRemovingVoicePack {
                ProgressView("正在移除語音包…").controlSize(.small)
            } else if !skillManager.voicePackInstalled {
                VStack(alignment: .leading, spacing: 5) {
                    Button {
                        skillManager.installVoicePack()
                    } label: {
                        Label(skillManager.voicePackInstallFailure == nil ? "下載並安裝語音包" : "重新安裝語音包",
                              systemImage: "arrow.down.circle")
                    }
                    .disabled(!VoicePackInstaller.supportsInstallation)
                    if !VoicePackInstaller.supportsInstallation {
                        Text("一鍵安裝需要 Apple Silicon 和 macOS 14 以上。仍可使用 macOS 內建女聲。")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if let failed = skillManager.voicePackInstallFailure {
                        Label("\(failed.title)未完成，請確認網路與磁碟空間後重試。", systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.secondary)
                    } else if KokoroSpeech.hasCachedClips {
                        Label("未安裝語音包，已合成音檔仍可用；未合成的文案使用 macOS 女聲。",
                              systemImage: "info.circle")
                            .font(.caption).foregroundStyle(.secondary)
                    } else {
                        Text("未安裝語音包，將使用 macOS 女聲。首次安裝建議預留至少 4 GB。")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            } else if voice != .system {
                if skillManager.isPreparingVoice {
                    ProgressView("正在準備語音…").controlSize(.small)
                } else if skillManager.voicePreparationFailed {
                    Label("無法準備 Kokoro 語音，暫用 macOS 內建女聲", systemImage: "exclamationmark.triangle")
                        .font(.caption).foregroundStyle(.secondary)
                } else {
                    Label("Kokoro 語音包已就緒", systemImage: "checkmark.circle")
                        .font(.caption).foregroundStyle(.secondary)
                }
            }
            if skillManager.voicePackInstalled || skillManager.voicePackRemovalFailed {
                Button(role: .destructive) {
                    confirmsVoicePackRemoval = true
                } label: {
                    Label(skillManager.voicePackRemovalFailed ? "重試移除語音包" : "移除語音包", systemImage: "trash")
                }
                .disabled(skillManager.isRemovingVoicePack || skillManager.voicePackInstallStep != nil)
            }
            if skillManager.voicePackRemovalFailed {
                Text("語音包未完全移除。已合成的音檔未受影響。")
                    .font(.caption).foregroundStyle(.secondary)
            }
            VStack(alignment: .leading, spacing: 7) {
                Text("語速").font(.headline)
                Picker("語速", selection: $voiceSpeed) {
                    ForEach(VoiceAlertSpeed.allCases) { speed in
                        Text(speed.title).tag(speed)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .fixedSize(horizontal: true, vertical: false)
            }
            soundLevel("語音音量", value: $voiceVolume) { skillManager.previewVoiceAlert() }
            Divider()
            soundLevel("倒數音音量", value: $countdownToneVolume) {
                skillManager.previewCountdownTone(countdownTone)
            }
            Picker("倒數音色", selection: $countdownTone) {
                ForEach(CountdownTone.allCases) { tone in
                    Text(tone.title).tag(tone)
                }
            }
            Stepper(countdownSeconds == 0 ? "倒數音已關閉" : "最後 \(countdownSeconds) 秒播放",
                    value: $countdownSeconds, in: CountdownTone.range)
                .accessibilityLabel("倒數音提示秒數")
                .help("只在計時器的語音提示開啟時播放；0 秒關閉")
        }
        .alert("移除 Kokoro 語音包？", isPresented: $confirmsVoicePackRemoval) {
            Button("取消", role: .cancel) {}
            Button("移除語音包", role: .destructive) { skillManager.removeVoicePack() }
        } message: {
            Text("會移除模型和安裝檔，保留已合成的提醒音檔。改了文案、人聲或語速，如果沒有對應的音檔，會用 macOS 女聲播報。")
        }
    }

    private func soundLevel(_ title: String, value: Binding<Double>, preview: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title + "：" + value.wrappedValue.formatted(.percent.precision(.fractionLength(0))))
                .font(.headline)
            HStack(spacing: 10) {
                Slider(value: value, in: SettingsBackup.volumeRange, step: 0.05) { Text(title) }
                    .labelsHidden()
                Button(action: preview) { Label("試聽", systemImage: "play.fill") }
                    .disabled(value.wrappedValue == 0)
                    .accessibilityLabel("試聽" + title)
            }
        }
    }

    private var windowControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 7) {
                Text("設定頁大小").font(.headline)
                ViewThatFits(in: .horizontal) {
                    pageScalePicker
                        .pickerStyle(.segmented)
                        .fixedSize(horizontal: true, vertical: false)
                    pageScalePicker
                        .pickerStyle(.menu)
                }
            }
            Divider()
            Text("浮窗大小：\(String(format: "%.1fx", uiScale))").font(.headline)
            Slider(value: $uiScale, in: SettingsBackup.scaleRange, step: 0.1) { Text("浮窗大小") }
                .labelsHidden()
            Divider()
            HStack {
                Toggle("全域快捷鍵", isOn: $globalShortcutsEnabled)
                Spacer()
                Button("授權輸入監控…") {
                    if !CGRequestListenEventAccess(),
                       let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ListenEvent") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .disabled(!globalShortcutsEnabled || !skillManager.skills.contains { $0.isEnabled && !$0.key.isEmpty })
            }
            Toggle("只在遊戲前景觸發", isOn: $foregroundOnly)
                .disabled(gameBundle.isEmpty || !globalShortcutsEnabled)
            Menu {
                ForEach(runningGames) { game in
                    Button(game.name) {
                        gameBundle = game.id
                        gameName = game.name
                    }
                }
                if runningGames.isEmpty { Text("沒有其他正在執行的 App") }
            } label: {
                Label(gameBundle.isEmpty ? "選擇遊戲 App" : (gameName.isEmpty ? gameBundle : gameName),
                      systemImage: "gamecontroller")
                    .lineLimit(1)
            }
            .help("從正在執行的 App 選擇遊戲")
        }
        .onAppear(perform: refreshRunningGames)
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) { _ in
            refreshRunningGames()
        }
    }

    private var pageScalePicker: some View {
        Picker("設定頁大小", selection: $pageScale) {
            ForEach(SettingsPageScale.allCases) { option in
                Text("\(option.label) \(option.rawValue)%").tag(option)
            }
        }
        .labelsHidden()
    }

    private var backupControls: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Button(action: importBackup) { Label("匯入設定…", systemImage: "square.and.arrow.down") }
                Button(action: exportBackup) { Label("匯出設定…", systemImage: "square.and.arrow.up") }
                    .disabled(skillManager.needsStarterChoice)
            }
            Divider()
            Toggle("自動檢查更新", isOn: Binding(
                get: { updates.automaticallyChecks },
                set: { updates.setAutomaticallyChecks($0) }
            ))
            HStack {
                Button(action: updates.check) { Label("檢查更新…", systemImage: "arrow.triangle.2.circlepath") }
                    .disabled(!updates.canCheck)
                Spacer()
                versionSection
            }
        }
    }

    private func openProfileEditor(_ edit: ProfileEdit) {
        stopRecordingKey()
        skillManager.isEditingVoiceAlerts = true
        profileEdit = edit
    }

    private func stopRecordingKey() {
        if editingSkillId != nil { skillManager.isEditingVoiceAlerts = false }
        editingSkillId = nil
        inputMonitor.stopMonitoring()
    }

    private func iconMenu(data: Data?, skillID: UUID?) -> some View {
        let slotSize: CGFloat = 24
        let iconSize: CGFloat = 15

        return Menu {
            Button(data == nil ? "選擇圖示…" : "替換圖示…") {
                iconTarget = skillID
                isChoosingIcon = true
            }
            if data != nil {
                Button("移除圖示", role: .destructive) {
                    if let skillID {
                        skillManager.setIcon(nil, for: skillID)
                    }
                }
            }
        } label: {
            Color.clear
                .frame(width: slotSize, height: slotSize)
                .contentShape(Rectangle())
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .frame(width: slotSize, height: slotSize)
        // Keep the preview outside the native menu label so it cannot size the control.
        .overlay {
            Group {
                if let data {
                    SkillIcon(data: data, size: iconSize, cornerRadius: 2).equatable()
                } else {
                    Image(systemName: "photo")
                        .resizable()
                        .scaledToFit()
                        .foregroundColor(.secondary)
                        .frame(width: iconSize, height: iconSize)
                }
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
        .help(data == nil ? "選擇圖示" : "替換或移除圖示")
        .accessibilityLabel("計時器圖示")
    }

    private func noteField(text: Binding<String>) -> some View {
        TextField("備註", text: Binding(
            get: { text.wrappedValue },
            set: { text.wrappedValue = Skill.limitedNote($0) }
        ))
        .textFieldStyle(.roundedBorder)
        .help("最多 \(Skill.noteLimit) 個字元，留空不顯示")
        .accessibilityHint("最多 \(Skill.noteLimit) 個字元，留空不顯示")
    }

    private var versionSection: some View {
        let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
        
        return Text("Version: \(version)")
            .font(.caption)
            .foregroundColor(.secondary)
            .padding(.bottom, 5)
    }

    private func importBackup() {
        let panel = NSOpenPanel()
        panel.title = "匯入設定"
        panel.allowedContentTypes = [.json]
        panel.allowsMultipleSelection = false
        openBackupPanel(panel) { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let backup = try SettingsBackup.readImport(from: url)
                pendingImport = PendingImport(filename: url.lastPathComponent, backup: backup)
                confirmsImport = true
            } catch {
                let message = error is DecodingError ? "請選擇由 Cooldown Timer 匯出的 JSON 檔。" : error.localizedDescription
                backupNotice = BackupNotice(title: "無法匯入設定", message: message)
            }
        }
    }

    private func exportBackup() {
        let panel = NSSavePanel()
        panel.title = "匯出設定"
        panel.allowedContentTypes = [.json]
        panel.nameFieldStringValue = "CooldownTimer-settings.json"
        openBackupPanel(panel) { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                guard let backup = skillManager.makeBackup(uiScale: uiScale, voiceVolume: voiceVolume) else { return }
                try backup.encodedForExport().write(to: url, options: .atomic)
            } catch {
                backupNotice = BackupNotice(title: "無法匯出設定", message: error.localizedDescription)
            }
        }
    }

    private func openBackupPanel(_ panel: NSSavePanel, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        stopRecordingKey()
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: completion)
        } else {
            panel.begin(completionHandler: completion)
        }
    }
    
}

private struct ShortcutSharingHint: View {
    let key: String
    let targets: [String]
    var selectedIsDisabled = false

    var body: some View {
        if !key.isEmpty && targets.count >= (selectedIsDisabled ? 1 : 2) {
            let names = targets.map { $0.isEmpty ? "未命名" : $0 }.joined(separator: "、")
            let verb = targets.count > 1 ? "會一起觸發" : "會觸發"
            Label {
                VStack(alignment: .leading, spacing: 3) {
                    Text("按「\(key)」\(verb)：\(names)")
                    if selectedIsDisabled { Text("此計時器已停用，不會觸發。").foregroundStyle(.secondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
            } icon: {
                Image(systemName: "keyboard")
                    .foregroundStyle(.secondary)
            }
            .font(.caption)
            .padding(8)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 6))
        }
    }
}

private struct NewSkillEditor: View {
    let shortcutTargets: (String) -> [Skill]
    let onAdd: (Skill) -> Void
    @Environment(\.dismiss) private var dismiss
    @StateObject private var monitor = KeyMonitor()
    @State private var name = ""
    @State private var key = ""
    @State private var cooldown = "10"
    @State private var note = ""
    @State private var iconData: Data?
    @State private var endMode = Skill.EndMode.ready
    @State private var recordsKey = false
    @State private var choosesIcon = false
    @State private var showsIconError = false
    @FocusState private var focusesName: Bool

    private var draft: Skill? {
        let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, !recordsKey,
              let seconds = Double(cooldown), seconds.isFinite, seconds >= 0 else { return nil }
        var skill = Skill(name: name, key: key, cooldown: seconds)
        skill.note = Skill.limitedNote(note)
        skill.iconData = iconData
        skill.endMode = endMode
        return skill
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("新增計時器").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
                GridRow {
                    Text("名稱")
                    TextField("例如：神聖祈禱", text: $name)
                        .focused($focusesName)
                }
                GridRow {
                    Text("時間（秒）")
                    TextField("10", text: $cooldown).frame(width: 90)
                }
            }
            .textFieldStyle(.roundedBorder)

            DisclosureGroup("進階設定") {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
                    GridRow {
                        Text("快捷鍵")
                        Button(recordsKey ? "取消錄製" : key.isEmpty ? "錄製快捷鍵" : key) {
                            if recordsKey {
                                recordsKey = false
                                monitor.stopMonitoring()
                            } else {
                                focusesName = false
                                recordsKey = true
                                monitor.startRecording()
                            }
                        }
                    }
                    GridRow {
                        Text("圖示")
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                if let iconData {
                                    SkillIcon(data: iconData, size: 22, cornerRadius: 3).equatable()
                                }
                                Menu {
                                    Button(iconData == nil ? "選擇圖示…" : "替換圖示…") { choosesIcon = true }
                                    if iconData != nil {
                                        Button("移除圖示", role: .destructive) { iconData = nil }
                                    }
                                } label: {
                                    Image(systemName: "photo")
                                }
                                .fixedSize()
                                .accessibilityLabel("計時器圖示")
                            }
                            SkillIconSpecs()
                        }
                    }
                    GridRow {
                        Text("備註")
                        TextField("例如：69%", text: $note)
                            .textFieldStyle(.roundedBorder)
                            .onChange(of: note) { note = Skill.limitedNote($0) }
                    }
                    GridRow {
                        Text("歸零後")
                        Picker("歸零後", selection: $endMode) {
                            Text("就緒").tag(Skill.EndMode.ready)
                            Text("到期提醒").tag(Skill.EndMode.reminder)
                            Text("循環").tag(Skill.EndMode.repeatCountdown)
                        }
                        .labelsHidden()
                    }
                }
                .padding(.top, 8)
                if !recordsKey {
                    let existing = shortcutTargets(key)
                    if !existing.isEmpty {
                        let draftName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        ShortcutSharingHint(key: key,
                                            targets: existing.map(\.name) + [draftName.isEmpty ? "新計時器" : draftName])
                    }
                }
            }

            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("新增") {
                    guard let draft else { return }
                    onAdd(draft)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(draft == nil)
            }
        }
        .padding(20)
        .frame(width: 360)
        .onAppear { focusesName = true }
        .onDisappear { monitor.stopMonitoring() }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didResignActiveNotification)) { _ in
            recordsKey = false
            monitor.stopMonitoring()
        }
        .onChange(of: monitor.lastKeyEvent) { event in
            guard recordsKey, !event.key.isEmpty else { return }
            key = event.key
            recordsKey = false
            monitor.stopMonitoring()
        }
        .fileImporter(isPresented: $choosesIcon, allowedContentTypes: [.image]) { result in
            do { iconData = try SkillIconImport.thumbnailData(from: result.get()) }
            catch { showsIconError = true }
        }
        .alert("無法匯入圖示", isPresented: $showsIconError) {
            Button("好", role: .cancel) {}
        } message: {
            Text("請選擇可開啟的圖片，例如 PNG 或 JPG。")
        }
    }
}

private struct ProfileNameEditor: View {
    let title: String
    let onSave: (String) -> Void
    @State private var name: String
    @Environment(\.dismiss) private var dismiss

    init(title: String, initialName: String, onSave: @escaping (String) -> Void) {
        self.title = title
        self.onSave = onSave
        _name = State(initialValue: initialName)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            TextField("配置名稱", text: $name)
                .textFieldStyle(.roundedBorder)
                .onChange(of: name) { name = String($0.prefix(24)) }
            HStack {
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("儲存") {
                    onSave(name)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(TimerProfile.normalizedName(name).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 320)
    }
}

private struct VoiceAlertSettings: View {
    @EnvironmentObject private var skillManager: SkillManager
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SkillManager.voiceVolumeKey) private var voiceVolume = 1.0
    @State private var seconds: [String]
    @State private var messages: [String]
    private let skill: Skill

    init(skill: Skill) {
        self.skill = skill
        _seconds = State(initialValue: skill.voiceAlerts.map { String($0.seconds) })
        _messages = State(initialValue: skill.voiceAlerts.map(\.message))
    }

    private var alerts: [VoiceAlert]? {
        let parsed = seconds.compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
        guard parsed.count == seconds.count, parsed.allSatisfy({ $0 >= 0 }) else { return nil }
        return zip(parsed, messages).map { VoiceAlert(seconds: $0.0, message: $0.1) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("進階語音提醒")
                .font(.title2.bold())
            Text(skill.name)
                .foregroundStyle(.secondary)

            HStack {
                Text("剩餘秒數").frame(width: 70, alignment: .leading)
                Text("提醒文案")
                Spacer()
            }
            .font(.caption)
            .foregroundStyle(.secondary)

            ForEach(seconds.indices, id: \.self) { index in
                let preview = VoiceAlert(seconds: 0, message: messages[index]).resolvedMessage(name: skill.name)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        TextField("提醒 \(index + 1) 的剩餘秒數", text: $seconds[index], prompt: Text("秒"))
                            .multilineTextAlignment(.trailing)
                            .frame(width: 70)
                        TextField("提醒 \(index + 1) 的文案", text: $messages[index], prompt: Text(VoiceAlert.nameToken))
                        Button {
                            skillManager.previewVoiceAlert(preview)
                        } label: {
                            Image(systemName: "play.fill")
                        }
                        .help("試聽")
                        .accessibilityLabel("試聽第 \(index + 1) 組提醒")
                        .disabled(preview.isEmpty || voiceVolume == 0)
                    }
                    if let status = skillManager.offlineVoiceStatus(for: preview) {
                        Text(status).font(.caption).foregroundStyle(.secondary)
                    }
                }
                .textFieldStyle(.roundedBorder)
            }

            Text("最多三組提醒。用「\(VoiceAlert.nameToken)」代入計時器名稱，文案留空可停用該組。")
                .font(.caption)
                .foregroundStyle(.secondary)

            if alerts == nil {
                Text("剩餘秒數須為 0 或正整數。")
                    .font(.caption)
                    .foregroundStyle(.red)
            }

            HStack {
                Button("恢復預設") {
                    seconds = VoiceAlert.defaults.map { String($0.seconds) }
                    messages = VoiceAlert.defaults.map(\.message)
                }
                Spacer()
                Button("取消") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Button("儲存") {
                    guard let alerts else { return }
                    skillManager.setVoiceAlerts(alerts, for: skill.id)
                    dismiss()
                }
                .keyboardShortcut(.defaultAction)
                .disabled(alerts == nil)
            }
        }
        .padding(20)
        .frame(width: 480)
    }
}
