import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var skillManager: SkillManager
    @EnvironmentObject private var updates: AppUpdates
    @Binding var uiScale: Double
    @AppStorage(SkillManager.voiceVolumeKey) private var voiceVolume = 1.0
    @AppStorage(SkillManager.countdownToneKey) private var countdownTone = CountdownTone.soft
    @AppStorage(SkillManager.countdownToneSecondsKey) private var countdownSeconds = CountdownTone.defaultSeconds
    @AppStorage(SkillManager.countdownToneVolumeKey) private var countdownToneVolume = CountdownTone.defaultVolume
    @AppStorage(SkillManager.foregroundOnlyKey) private var foregroundOnly = false
    @AppStorage(SkillManager.gameBundleKey) private var gameBundle = ""
    @AppStorage(SkillManager.gameNameKey) private var gameName = ""
    @State private var runningGames: [GameOption] = []

    private struct GameOption: Identifiable {
        let id: String
        let name: String
    }
    
    @StateObject private var inputMonitor = KeyMonitor()
    @Environment(\.dismiss) var dismiss
    
    @State private var showsNewSkill = false
    @State private var showsIconGuide = false
    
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
        VStack(spacing: 20) {
            VStack(spacing: 10) {
                HStack {
                    Text("按鍵設定").font(.title)
                    Spacer()
                    Button {
                        showsIconGuide.toggle()
                    } label: {
                        HStack(spacing: 6) {
                            Label("圖示說明", systemImage: "questionmark.circle")
                            Image(systemName: showsIconGuide ? "chevron.up" : "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(.bordered)
                    .accessibilityValue(showsIconGuide ? "已展開" : "已收合")
                }

                if showsIconGuide {
                    TimerIconGuide()
                }
            }

            if skillManager.needsStarterChoice {
                starterControls
            } else {
                profileTabs
            }
            
            List {
                ForEach($skillManager.skills) { $skill in
                    HStack {
                        Button(action: {
                            skill.isVisible.toggle()
                            skillManager.save()
                        }) {
                            Image(systemName: skill.isVisible ? "eye" : "eye.slash")
                                .foregroundColor(skill.isVisible ? .blue : .gray)
                                .frame(width: 20)
                        }
                        .buttonStyle(.plain)
                        .help(skill.isVisible ? "點擊隱藏" : "點擊顯示")

                        iconMenu(data: skill.iconData, skillID: skill.id)
                        
                        TextField("名稱", text: $skill.name)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .frame(width: 80)
                            .onChange(of: skill.name) { _ in skillManager.save() }
                        
                        Button(action: {
                            editingSkillId = skill.id
                            inputMonitor.startMonitoring()
                        }) {
                            Text(editingSkillId == skill.id ? "..." : skill.key)
                                .font(.system(.body, design: .monospaced))
                                .frame(width: 60, height: 20)
                                .background(editingSkillId == skill.id ? Color.red.opacity(0.8) : Color.blue.opacity(0.2))
                                .cornerRadius(4)
                                .foregroundColor(editingSkillId == skill.id ? .white : .primary)
                        }
                        .buttonStyle(.plain)
                        .onChange(of: skill.key) { _ in skillManager.save() }

                        noteField(text: $skill.note)
                            .onChange(of: skill.note) { _ in skillManager.save() }
                        
                        Spacer()
                        
                        TextField("秒數", value: $skill.cooldown, format: .number)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .frame(width: 60)
                            .multilineTextAlignment(.trailing)
                            .onChange(of: skill.cooldown) { _ in skillManager.save() }
                        
                        Text("秒")
                            .foregroundColor(.secondary)

                        Button {
                            skillManager.testCountdown(id: skill.id)
                        } label: {
                            Image(systemName: "play.fill")
                                .font(.system(size: 11))
                                .frame(width: 23, height: 23)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(skill.isAwaitingShortcut)
                        .help(skill.isAwaitingShortcut ? "按原快捷鍵確認提醒" : "試跑此計時器")
                        .accessibilityLabel("試跑\(skill.name)")

                        voiceControls(for: $skill)
                        
                        endModeButton(.reminder, symbol: "bell", label: "到期提醒", skill: $skill)
                        endModeButton(.repeatCountdown, symbol: "repeat", label: "循環", skill: $skill)
                        
                        Button(action: {
                            if let index = skillManager.skills.firstIndex(where: { $0.id == skill.id }) {
                                skillManager.removeSkill(at: index)
                            }
                        }) {
                            Image(systemName: "trash")
                        }
                        .foregroundColor(.red)
                        .buttonStyle(.plain)
                        .help("刪除此計時器")
                        .accessibilityLabel("刪除\(skill.name)")
                        .padding(.leading, 8)
                    }
                    .padding(.vertical, 2)
                    .background(skill.isVisible ? Color.clear : Color.gray.opacity(0.1))
                }
                .onMove { source, destination in
                    skillManager.move(from: source, to: destination)
                }
            }
            .id(skillManager.activeProfileID)
            
            Divider()

            HStack {
                Toggle("只在遊戲前景觸發", isOn: $foregroundOnly)
                    .disabled(gameBundle.isEmpty)
                Spacer()
                Menu {
                    ForEach(runningGames) { game in
                        Button(game.name) {
                            gameBundle = game.id
                            gameName = game.name
                        }
                    }
                    if runningGames.isEmpty {
                        Text("沒有其他正在執行的 App")
                    }
                } label: {
                    Label(gameBundle.isEmpty ? "選擇遊戲 App" : (gameName.isEmpty ? gameBundle : gameName),
                          systemImage: "gamecontroller")
                        .lineLimit(1)
                }
                .fixedSize()
                .help("從正在執行的 App 選擇遊戲")
            }
            .onAppear(perform: refreshRunningGames)
            .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didActivateApplicationNotification)) { _ in
                refreshRunningGames()
            }
            
            HStack {
                Toggle("自動檢查更新", isOn: Binding(
                    get: { updates.automaticallyChecks },
                    set: { updates.setAutomaticallyChecks($0) }
                ))
                Spacer()
                Button(action: updates.check) {
                    Label("檢查更新…", systemImage: "arrow.triangle.2.circlepath")
                }
                .disabled(!updates.canCheck)
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("介面大小縮放: \(String(format: "%.1fx", uiScale))")
                    .font(.headline)
                HStack {
                    Text("小")
                    Slider(value: $uiScale, in: SettingsBackup.scaleRange, step: 0.1)
                    Text("大")
                }

                Text("語音音量：\(voiceVolume.formatted(.percent.precision(.fractionLength(0))))")
                    .font(.headline)
                HStack {
                    Image(systemName: "speaker.slash")
                        .accessibilityHidden(true)
                    Slider(value: $voiceVolume, in: SettingsBackup.volumeRange, step: 0.05) {
                        Text("語音音量")
                    }
                    .labelsHidden()
                    Image(systemName: "speaker.wave.3")
                        .accessibilityHidden(true)
                    Button {
                        skillManager.previewVoiceAlert()
                    } label: {
                        Label("試聽", systemImage: "play.fill")
                    }
                    .disabled(voiceVolume == 0)
                }

                Text("倒數音音量：\(countdownToneVolume.formatted(.percent.precision(.fractionLength(0))))")
                    .font(.headline)
                HStack {
                    Image(systemName: "speaker.slash")
                        .accessibilityHidden(true)
                    Slider(value: $countdownToneVolume, in: SettingsBackup.volumeRange, step: 0.05) {
                        Text("倒數音音量")
                    }
                    .labelsHidden()
                    Image(systemName: "speaker.wave.3")
                        .accessibilityHidden(true)
                }
                HStack {
                    Picker("倒數音", selection: $countdownTone) {
                        ForEach(CountdownTone.allCases) { tone in
                            Text(tone.title).tag(tone)
                        }
                    }
                    .fixedSize()
                    Stepper(countdownSeconds == 0 ? "關閉" : "最後 \(countdownSeconds) 秒",
                            value: $countdownSeconds, in: CountdownTone.range)
                        .fixedSize()
                        .accessibilityLabel("倒數音提示秒數")
                    Button {
                        skillManager.previewCountdownTone(countdownTone)
                    } label: {
                        Image(systemName: "play.fill")
                    }
                    .help("試聽倒數音")
                    .accessibilityLabel("試聽倒數音")
                    .disabled(countdownToneVolume == 0)
                }
                .help("只在計時器的語音提示開啟時播放；0 秒關閉")
            }
            .padding(.horizontal)
            
            Divider()
            
            Button {
                stopRecordingKey()
                skillManager.isEditingVoiceAlerts = true
                showsNewSkill = true
            } label: {
                Label("新增計時器", systemImage: "plus")
            }
            .disabled(skillManager.needsStarterChoice)
            
            Divider()
            
            HStack {
                Button(action: importBackup) {
                    Label("匯入設定…", systemImage: "square.and.arrow.down")
                }
                Button(action: exportBackup) {
                    Label("匯出設定…", systemImage: "square.and.arrow.up")
                }
                .disabled(skillManager.needsStarterChoice)
                Spacer()
                versionSection
            }
        }
        .padding()
        .frame(minWidth: 580, minHeight: 500)
        .sheet(isPresented: $showsNewSkill, onDismiss: {
            skillManager.isEditingVoiceAlerts = false
        }) {
            NewSkillEditor { skillManager.addSkill($0) }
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
        }
        .sheet(item: $voiceAlertSkill, onDismiss: {
            skillManager.isEditingVoiceAlerts = false
        }) { skill in
            VoiceAlertSettings(skill: skill)
                .environmentObject(skillManager)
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
            
            if let id = editingSkillId {
                if let index = skillManager.skills.firstIndex(where: { $0.id == id }) {
                    skillManager.skills[index].key = event.key
                }
                editingSkillId = nil
                inputMonitor.stopMonitoring()
            }
        }
        .onChange(of: uiScale) { _ in skillManager.backUpSettings() }
        .onChange(of: voiceVolume) { _ in skillManager.backUpSettings() }
        .onChange(of: countdownToneVolume) { _ in skillManager.backUpSettings() }
        .onChange(of: skillManager.activeProfileID) { _ in
            stopRecordingKey()
        }
        .onDisappear {
            inputMonitor.stopMonitoring()
        }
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

    private var profileTabs: some View {
        HStack {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(skillManager.profiles) { profile in
                            let active = profile.id == skillManager.activeProfileID
                            Button { skillManager.selectProfile(profile.id) } label: {
                                Text(profile.name)
                                    .lineLimit(1)
                                    .padding(.horizontal, 10)
                                    .frame(height: 28)
                                    .background(active ? Color.accentColor.opacity(0.16) : Color.secondary.opacity(0.08),
                                                in: RoundedRectangle(cornerRadius: 5))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(active ? [.isSelected] : [])
                            .help(profile.name)
                            .id(profile.id)
                        }
                    }
                    .padding(.vertical, 2)
                }
                .onAppear {
                    if let id = skillManager.activeProfileID { proxy.scrollTo(id) }
                }
                .onChange(of: skillManager.activeProfileID) { id in
                    if let id { proxy.scrollTo(id) }
                }
            }
            Button { openProfileEditor(.create) } label: {
                Image(systemName: "plus").frame(width: 18)
            }
            .help("新增空白配置")
            .accessibilityLabel("新增配置")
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
                    Image(systemName: "ellipsis").frame(width: 18)
                }
                .menuIndicator(.hidden)
                .fixedSize()
                .help("配置選項")
                .accessibilityLabel("配置選項")
            }
        }
    }

    private func openProfileEditor(_ edit: ProfileEdit) {
        stopRecordingKey()
        skillManager.isEditingVoiceAlerts = true
        profileEdit = edit
    }

    private func stopRecordingKey() {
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

    private func voiceControls(for skill: Binding<Skill>) -> some View {
        let enabled = skill.wrappedValue.voiceAlertsEnabled
        let toggleTitle = enabled ? "關閉語音提示" : "開啟語音提示"
        let outline = RoundedRectangle(cornerRadius: 5)

        return HStack(spacing: 0) {
            Button {
                skill.wrappedValue.voiceAlertsEnabled.toggle()
                skillManager.save()
            } label: {
                Image(systemName: enabled ? "speaker.wave.2.fill" : "speaker.slash")
                    .foregroundStyle(enabled ? Color.accentColor : Color.secondary)
                    .frame(width: 27, height: 24)
                    .contentShape(Rectangle())
            }
            .help(toggleTitle)
            .accessibilityLabel(toggleTitle)

            Divider().frame(height: 16)
                .accessibilityHidden(true)

            Button {
                stopRecordingKey()
                skillManager.isEditingVoiceAlerts = true
                voiceAlertSkill = skill.wrappedValue
            } label: {
                Image(systemName: "gearshape")
                    .foregroundStyle(.primary)
                    .frame(width: 27, height: 24)
                    .contentShape(Rectangle())
            }
            .help("進階語音提醒")
            .accessibilityLabel("\(skill.wrappedValue.name)的進階語音提醒")
        }
        .buttonStyle(.borderless)
        .background(outline.fill(Color.primary.opacity(0.035)))
        .overlay { outline.strokeBorder(Color.primary.opacity(0.19)).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("語音提醒")
    }

    private func noteField(text: Binding<String>) -> some View {
        TextField("備註", text: Binding(
            get: { text.wrappedValue },
            set: { text.wrappedValue = Skill.limitedNote($0) }
        ))
        .textFieldStyle(.roundedBorder)
        .frame(width: 86)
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
                let backup = try SettingsBackup.decode(Data(contentsOf: url))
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
                try backup.encoded().write(to: url, options: .atomic)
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
    
    private func endModeButton(_ mode: Skill.EndMode, symbol: String, label: String, skill: Binding<Skill>) -> some View {
        let enabled = skill.wrappedValue.endMode == mode
        let help = enabled && mode == .reminder ? "到期提醒已開啟：按原快捷鍵重新倒數" : label
        return Button {
            skill.wrappedValue.endMode = enabled ? .ready : mode
            skillManager.save()
        } label: {
            Image(systemName: symbol)
                .foregroundStyle(enabled ? Color.orange : Color.secondary)
                .frame(width: 23, height: 23)
                .background(enabled ? Color.orange.opacity(0.15) : Color.clear, in: RoundedRectangle(cornerRadius: 4))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
        .accessibilityLabel(label)
        .accessibilityValue(enabled ? "已開啟" : "已關閉")
    }
}

struct TimerIconGuide: View {
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            group("語音提示") {
                item("speaker.wave.2.fill", "語音", "開關語音播報。", tint: .blue)
                item("gearshape", "語音設定", "調整播報秒數和文案。")
            }

            Divider()

            group("倒數歸零") {
                item("bell", "到期提醒", "提醒會保留，按原快捷鍵才會重開倒數。", tint: .orange)
                item("repeat", "循環", "歸零後自動重跑，與到期提醒只能擇一。", tint: .orange)
            }

            Divider()

            group("管理") {
                item("play.fill", "試跑", "直接啟動此列倒數，不必切回遊戲。")
                item("trash", "刪除", "移除此計時器。", tint: .red)
            }
        }
        .padding(12)
        .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 7))
        .overlay { RoundedRectangle(cornerRadius: 7).strokeBorder(Color.primary.opacity(0.1)) }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func group<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func item(_ symbol: String, _ title: String, _ detail: String, tint: Color = .secondary) -> some View {
        HStack(alignment: .top, spacing: 6) {
            Image(systemName: symbol)
                .font(.system(size: 13))
                .foregroundStyle(tint)
                .frame(width: 17, height: 17)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct NewSkillEditor: View {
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
        guard !name.isEmpty, !key.isEmpty, !recordsKey,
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
                    Text("快捷鍵")
                    Button(recordsKey ? "請按下快捷鍵" : key.isEmpty ? "錄製快捷鍵" : key) {
                        focusesName = false
                        recordsKey = true
                        monitor.startMonitoring()
                    }
                }
                GridRow {
                    Text("CD（秒）")
                    TextField("10", text: $cooldown).frame(width: 90)
                }
            }
            .textFieldStyle(.roundedBorder)

            DisclosureGroup("進階設定") {
                Grid(alignment: .leading, horizontalSpacing: 12, verticalSpacing: 9) {
                    GridRow {
                        Text("圖示")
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
                .textFieldStyle(.roundedBorder)
            }

            Text("「\(VoiceAlert.nameToken)」會代入計時器名稱。文案留空可停用該組提醒。")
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
