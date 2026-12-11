import SwiftUI
import StoreKit
import UniformTypeIdentifiers
import AuthenticatorCore
import AuthenticatorApplication

extension UTType { static let stillBackup = UTType(exportedAs: "design.still.encrypted-backup", conformingTo: .data) }

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.stillBackup, .data] }
    let data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else { throw CocoaError(.fileReadCorruptFile) }
        self.data = data
    }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}

struct SettingsView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var membership: Membership
    @State private var manageSubscription = false
    @AppStorage("language") private var language = AppLanguage.system.rawValue
    var body: some View {
        Form {
            Section("settings.preferences") {
                Picker("settings.language", selection: $language) {
                    Text("language.system").tag(AppLanguage.system.rawValue)
                    Text("简体中文").tag(AppLanguage.chinese.rawValue)
                    Text("English").tag(AppLanguage.english.rawValue)
                }.accessibilityIdentifier("languagePicker")
            }
            Section("membership.title") {
                if membership.access == .active {
                    Button("membership.manage") { manageSubscription = true }
                } else if membership.access == .trial, let end = membership.trialEnd {
                    LabeledContent("membership.trialUntil") { Text(end, style: .date) }
                } else {
                    NavigationLink("membership.view") { MonthlySubscriptionView() }
                }
            }
            Section("settings.protection") {
                Label(LocalizedStringKey(model.syncKey), systemImage: "icloud")
                if membership.access.canUseAccounts {
                    Button("sync.now") { Task { await model.sync(restoreOnly: false) } }.disabled(model.isBusy)
                }
                NavigationLink("backup.title") { BackupView() }
                NavigationLink("migration.title") { MigrationView() }
                NavigationLink("deleted.title") { DeletedAccountsView() }
            }
            Section { Text("settings.cloudDetail").font(.footnote).foregroundStyle(Theme.muted) }
            Section { Text("STILL. / AUTHENTICATOR").font(.caption).tracking(2) }
        }
        .scrollContentBackground(.hidden).background(Theme.paper)
        .navigationTitle("settings.title")
        .manageSubscriptionsSheet(isPresented: $manageSubscription)
    }
}

struct MigrationView: View {
    @EnvironmentObject private var model: AppModel
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var restored = false
    @State private var method = 0
    var body: some View {
        GeometryReader { geometry in
            ScrollView {
                let expanded = AdaptiveLayout.resolve(width: geometry.size.width, accessibility: typeSize.isAccessibilitySize) == .expanded
                let layout = expanded ? AnyLayout(HStackLayout(alignment: .top, spacing: 30)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 22))
                layout {
                    VStack(alignment: .leading, spacing: 18) {
                        Text("migration.headline").font(.system(.largeTitle, design: .serif))
                        Text("migration.intro").font(.subheadline).foregroundStyle(Theme.muted)
                        Image(systemName: "iphone.gen3.radiowaves.left.and.right").font(.system(size: 65, weight: .ultraLight)).frame(maxWidth: .infinity, minHeight: 120).foregroundStyle(Theme.green)
                        Picker("migration.method", selection: $method) {
                            Text("migration.cloud").tag(0)
                            Text("migration.local").tag(1)
                            Text("migration.file").tag(2)
                        }.pickerStyle(.inline).labelsHidden()
                    }.frame(maxWidth: .infinity)
                    VStack(alignment: .leading, spacing: 20) {
                        if restored {
                            Label("migration.complete", systemImage: "checkmark.shield").font(.title2)
                            Text("migration.verify").foregroundStyle(Theme.muted)
                        } else if method == 0 {
                            Text("migration.cloud").font(.title2)
                            Text("migration.cloudDetail").font(.subheadline).foregroundStyle(Theme.muted)
                            Button { Task { await model.sync(restoreOnly: true); restored = model.errorKey == nil } } label: { Label("migration.restore", systemImage: "icloud.and.arrow.down") }.buttonStyle(PrimaryStyle()).disabled(model.isBusy)
                            if model.isBusy { ProgressView() }
                        } else if method == 1 {
                            Text("migration.local").font(.title2)
                            Text("migration.localDetail").font(.subheadline).foregroundStyle(Theme.muted)
                            NavigationLink("backup.title") { BackupView() }.buttonStyle(PrimaryStyle())
                            NavigationLink("restore.title") { RestoreBackupView() }
                        } else {
                            Text("migration.file").font(.title2)
                            Text("migration.fileDetail").font(.subheadline).foregroundStyle(Theme.muted)
                            NavigationLink("restore.title") { RestoreBackupView() }.buttonStyle(PrimaryStyle())
                        }
                        Text("migration.keepOld").font(.footnote).padding(18).background(Theme.soft, in: RoundedRectangle(cornerRadius: 16))
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.padding(25)
            }.background(Theme.paper)
        }.navigationTitle("migration.title").navigationBarTitleDisplayMode(.inline)
    }
}

struct BackupView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showExporter = false
    @State private var confirmed = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                Image(systemName: "doc.badge.lock").font(.system(size: 55, weight: .ultraLight)).foregroundStyle(Theme.green).frame(maxWidth: .infinity).padding(18)
                Text("backup.headline").font(.system(.largeTitle, design: .serif))
                Text("backup.detail").font(.subheadline).foregroundStyle(Theme.muted)
                if !model.recoveryKey.isEmpty {
                    Text("backup.recoveryKey").font(.headline)
                    Text(model.recoveryKey).font(.system(.body, design: .monospaced)).textSelection(.enabled)
                        .padding(17).background(Theme.soft, in: RoundedRectangle(cornerRadius: 16)).privacySensitive()
                    Toggle("backup.confirmKey", isOn: $confirmed)
                    Button("backup.export") { showExporter = true }.buttonStyle(PrimaryStyle()).disabled(!confirmed)
                    if model.exported { Label("backup.exported", systemImage: "checkmark.circle") }
                } else {
                    Button("backup.create") { model.prepareBackup() }.buttonStyle(PrimaryStyle()).disabled(model.vault.visibleAccounts.isEmpty)
                }
                Text("backup.warning").font(.footnote).foregroundStyle(Theme.muted)
            }.padding(25)
        }.background(Theme.paper).navigationTitle("backup.title").navigationBarTitleDisplayMode(.inline)
        .fileExporter(isPresented: $showExporter, document: model.backupData.map { BackupDocument(data: $0) }, contentType: .stillBackup, defaultFilename: "STILL-backup") { result in
            switch result {
            case .success: model.exported = true
            case .failure: model.errorKey = "error.backup"
            }
        }
        .onDisappear { model.clearBackup() }
    }
}

struct RestoreBackupView: View {
    @EnvironmentObject private var model: AppModel
    @State private var showImporter = false
    @State private var data: Data?
    @State private var recovery = ""
    @State private var completed = false
    @State private var failure = false
    var body: some View {
        Form {
            if completed {
                Section {
                    Label("migration.complete", systemImage: "checkmark.shield")
                    Text("migration.verify")
                }
            } else {
                Section("restore.file") {
                    Button(data == nil ? "restore.choose" : "restore.selected") { showImporter = true }
                }
                Section("backup.recoveryKey") {
                    SecureField("restore.keyPlaceholder", text: $recovery).textInputAutocapitalization(.characters).autocorrectionDisabled()
                }
                Section {
                    Button("migration.restore") {
                        do {
                            guard let data else { return }
                            try model.importBackup(data, recovery: recovery)
                            self.data = nil; recovery = ""; completed = true
                        } catch { failure = true }
                    }.disabled(data == nil || recovery.isEmpty)
                }
                Section { Text("restore.detail").font(.footnote) }
            }
        }.scrollContentBackground(.hidden).background(Theme.paper).navigationTitle("restore.title")
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.stillBackup, .data]) { result in
            do {
                let url = try result.get()
                let access = url.startAccessingSecurityScopedResource()
                defer { if access { url.stopAccessingSecurityScopedResource() } }
                let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize ?? 0
                guard size <= 10_000_000 else { throw AuthenticatorError.invalidParameters }
                data = try Data(contentsOf: url)
            } catch { failure = true }
        }
        .alert("error.title", isPresented: $failure) { Button("action.ok", role: .cancel) {} } message: { Text("error.restoreFile") }
    }
}

struct DeletedAccountsView: View {
    @EnvironmentObject private var model: AppModel
    var body: some View {
        List {
            ForEach(model.vault.deletedAccounts) { account in
                HStack {
                    VStack(alignment: .leading) { Text(account.displayName); Text(account.name).font(.caption).foregroundStyle(Theme.muted) }
                    Spacer()
                    Button("action.restore") { model.restoreDeleted(account.id) }
                }
            }
            if model.vault.deletedAccounts.isEmpty { Text("deleted.empty").foregroundStyle(Theme.muted) }
        }.navigationTitle("deleted.title")
    }
}
