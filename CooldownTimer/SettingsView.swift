import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct SettingsView: View {
    @EnvironmentObject var skillManager: SkillManager
    @EnvironmentObject private var updates: AppUpdates
    @Binding var uiScale: Double
    @AppStorage(SkillManager.voiceVolumeKey) private var voiceVolume = 1.0
    
    @StateObject private var inputMonitor = KeyMonitor()
    @Environment(\.dismiss) var dismiss
    
    @State private var newSkillName = ""
    @State private var newSkillKey = ""
    @State private var newSkillCD = ""
    @State private var newSkillNote = ""
    @State private var isRecordingKey = false
    
    @State private var editingSkillId: UUID? = nil
    @State private var newSkillIcon: Data?
    @State private var iconTarget: UUID?
    @State private var isChoosingIcon = false
    @State private var showsIconError = false
    @State private var voiceAlertSkill: Skill?
    @State private var pendingImport: PendingImport?
    @State private var confirmsImport = false
    @State private var backupNotice: BackupNotice?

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
            Text("按鍵設定")
                .font(.title)
            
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
                            isRecordingKey = false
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

                        voiceControls(for: $skill)
                        
                        Button(action: {
                            skill.repeatsWhenFinished.toggle()
                            skillManager.save()
                        }) {
                            Image(systemName: skill.repeatsWhenFinished ? "repeat.circle.fill" : "repeat.circle")
                                .foregroundColor(skill.repeatsWhenFinished ? .green : .gray)
                                .frame(width: 20)
                        }
                        .buttonStyle(.plain)
                        .help(skill.repeatsWhenFinished ? "歸零後會重新倒數" : "歸零後停止")
                        .padding(.leading, 8)
                        
                        Button(action: {
                            if let index = skillManager.skills.firstIndex(where: { $0.id == skill.id }) {
                                skillManager.removeSkill(at: index)
                            }
                        }) {
                            Image(systemName: "trash")
                        }
                        .foregroundColor(.red)
                        .buttonStyle(.plain)
                        .padding(.leading, 8)
                    }
                    .padding(.vertical, 2)
                    .background(skill.isVisible ? Color.clear : Color.gray.opacity(0.1))
                }
                .onMove { source, destination in
                    skillManager.move(from: source, to: destination)
                }
            }
            
            Divider()
            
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
            }
            .padding(.horizontal)
            
            Divider()
            
            VStack(alignment: .leading, spacing: 15) {
                Text("新增按鍵").font(.headline)
                
                HStack(alignment: .bottom) {
                    VStack(alignment: .leading) {
                        Text("圖示")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        iconMenu(data: newSkillIcon, skillID: nil)
                    }

                    VStack(alignment: .leading) {
                        Text("名稱")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("例如: 章魚", text: $newSkillName)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .frame(width: 100)
                    }
                    
                    VStack(alignment: .leading) {
                        Text("按鍵")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        
                        Button(action: {
                            isRecordingKey = true
                            newSkillKey = "..."
                            inputMonitor.startMonitoring()
                        }) {
                            HStack {
                                if isRecordingKey {
                                    Image(systemName: "record.circle.fill")
                                        .foregroundColor(.red)
                                        .animateForever()
                                }
                                Text(newSkillKey.isEmpty ? "點擊設定" : newSkillKey)
                                    .fontWeight(.bold)
                            }
                            .frame(width: 90, height: 21)
                        }
                        .buttonStyle(.bordered)
                        .tint(isRecordingKey ? .red : .blue)
                    }
                    
                    VStack(alignment: .leading) {
                        Text("CD (秒)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        TextField("10", text: $newSkillCD)
                            .textFieldStyle(RoundedBorderTextFieldStyle())
                            .frame(width: 60)
                    }
                    
                    VStack(alignment: .leading) {
                        Text("備註")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        noteField(text: $newSkillNote)
                    }

                    Button(action: {
                        addSkill()
                    }) {
                        Image(systemName: "plus.circle.fill")
                            .font(.title2)
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.green)
                    .disabled(newSkillName.isEmpty || newSkillKey.isEmpty || newSkillKey == "..." || isRecordingKey)
                }
            }
            .padding()
            .background(Color.gray.opacity(0.1))
            .cornerRadius(10)
            
            Divider()
            
            HStack {
                Button(action: importBackup) {
                    Label("匯入設定…", systemImage: "square.and.arrow.down")
                }
                Button(action: exportBackup) {
                    Label("匯出設定…", systemImage: "square.and.arrow.up")
                }
                Spacer()
                versionSection
            }
        }
        .padding()
        .frame(minWidth: 580, minHeight: 500)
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
                } else {
                    newSkillIcon = data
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
                uiScale = incoming.backup.uiScale
                voiceVolume = incoming.backup.voiceVolume
                skillManager.restoreSkills(from: incoming.backup)
                pendingImport = nil
            }
        } message: { incoming in
            Text("「\(incoming.filename)」包含 \(incoming.backup.skills.count) 個計時器，將取代目前的 \(skillManager.skills.count) 個計時器、語音音量和介面縮放。正在進行的倒數也會停止。")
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
            else if isRecordingKey {
                newSkillKey = event.key
                isRecordingKey = false
                inputMonitor.stopMonitoring()
            }
        }
        .onChange(of: uiScale) { _ in skillManager.backUpSettings() }
        .onChange(of: voiceVolume) { _ in skillManager.backUpSettings() }
        .onDisappear {
            inputMonitor.stopMonitoring()
        }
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
                    } else {
                        newSkillIcon = nil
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
                if isRecordingKey { newSkillKey = "" }
                isRecordingKey = false
                editingSkillId = nil
                inputMonitor.stopMonitoring()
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
                let backup = SettingsBackup(skills: skillManager.skills, uiScale: uiScale, voiceVolume: voiceVolume)
                try backup.encoded().write(to: url, options: .atomic)
            } catch {
                backupNotice = BackupNotice(title: "無法匯出設定", message: error.localizedDescription)
            }
        }
    }

    private func openBackupPanel(_ panel: NSSavePanel, completion: @escaping (NSApplication.ModalResponse) -> Void) {
        if isRecordingKey { newSkillKey = "" }
        isRecordingKey = false
        editingSkillId = nil
        inputMonitor.stopMonitoring()
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window, completionHandler: completion)
        } else {
            panel.begin(completionHandler: completion)
        }
    }
    
    private func addSkill() {
        let cooldownString = newSkillCD.isEmpty ? "10" : newSkillCD
        
        if let cd = Double(cooldownString), !newSkillName.isEmpty, !newSkillKey.isEmpty {
            skillManager.addSkill(name: newSkillName, key: newSkillKey, cooldown: cd, iconData: newSkillIcon, note: newSkillNote)
            newSkillName = ""
            newSkillKey = ""
            newSkillCD = ""
            newSkillNote = ""
            newSkillIcon = nil
            isRecordingKey = false
        }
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
