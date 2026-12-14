import SwiftUI
import AuthenticatorCore
import AuthenticatorApplication

enum AppRoute: String, Identifiable { case subscription, add, settings, migration, backup, restore, deleted; var id: String { rawValue } }

struct RootView: View {
    @EnvironmentObject private var model: AppModel
    @EnvironmentObject private var membership: Membership
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.locale) private var locale
    @State private var route: AppRoute?
    @State private var search = ""

    var body: some View {
        GeometryReader { geometry in
            let expanded = AdaptiveLayout.resolve(width: geometry.size.width, accessibility: typeSize.isAccessibilitySize) == .expanded
            Group {
                if !model.isUnlocked { lockScreen }
                else if membership.access == .checking { ProgressView() }
                else if !membership.access.canUseAccounts { membershipGate }
                else {
                    HStack(spacing: 0) {
                        accountList(expanded: expanded)
                            .frame(maxWidth: expanded ? 310 : .infinity)
                        if expanded {
                            Divider()
                            accountDetail.frame(maxWidth: .infinity)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Theme.paper)
            .foregroundStyle(Theme.ink)
        }
        .overlay { if scenePhase != .active { Theme.paper.overlay(Image(systemName: "lock.shield").font(.largeTitle).foregroundStyle(Theme.green)).ignoresSafeArea() } }
        .onChange(of: membership.access) { _, access in
            if access == .active && route == .subscription { route = nil }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .background { route = nil; model.lock() }
        }
        .sheet(item: $route) { route in
            NavigationStack {
                Group {
                    switch route {
                    case .subscription: MonthlySubscriptionView()
                    case .add:
                        if membership.access.canUseAccounts { AddAccountView() }
                        else { MonthlySubscriptionView() }
                    case .settings: SettingsView()
                    case .migration: MigrationView()
                    case .backup: BackupView()
                    case .restore: RestoreBackupView()
                    case .deleted: DeletedAccountsView()
                    }
                }
                .toolbar {
                    if route != .add || !membership.access.canUseAccounts {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("action.close") { self.route = nil }
                        }
                    }
                }
            }
            .presentationDetents([.large])
        }
        .alert("error.title", isPresented: Binding(get: { model.errorKey != nil }, set: { if !$0 { model.errorKey = nil } })) {
            Button("action.ok") { model.errorKey = nil }
        } message: { Text(LocalizedStringKey(model.errorKey ?? "error.save")) }
    }

    private var membershipGate: some View {
        ScrollView {
            VStack(spacing: 20) {
                Image(systemName: "lock.shield").font(.system(size: 56, weight: .ultraLight)).foregroundStyle(Theme.green)
                Text(membership.access == .unavailable ? "membership.unavailable" : "membership.expired").font(.system(.largeTitle, design: .serif))
                Text("membership.benefits").foregroundStyle(Theme.muted)
                if membership.access == .unavailable {
                    Button("membership.retry") { Task { await membership.refresh() } }
                }
                Button("membership.view") { route = .subscription }.buttonStyle(PrimaryStyle())
                Divider()
                if !model.vault.visibleAccounts.isEmpty {
                    Button("backup.title") { route = .backup }
                }
                Button("migration.title") { route = .migration }
                Button("settings.title") { route = .settings }
            }.multilineTextAlignment(.center).frame(maxWidth: 400).padding(28)
                .frame(maxWidth: .infinity)
        }.scrollBounceBehavior(.basedOnSize)
    }

    private var lockScreen: some View {
        VStack(spacing: 24) {
            Text("STILL.").font(.system(size: 18, weight: .medium)).tracking(5)
            Image(systemName: "lock.shield").font(.system(size: 58, weight: .ultraLight)).foregroundStyle(Theme.green).padding(20)
            Text("lock.title").font(.largeTitle.weight(.medium))
            Text("lock.subtitle").font(.subheadline).foregroundStyle(Theme.muted).multilineTextAlignment(.center)
            Button {
                let reason = String(localized: "lock.reason", locale: locale)
                Task { await model.unlock(reason: reason) }
            } label: { Label("lock.unlock", systemImage: "lock.open").frame(maxWidth: 300) }
            .buttonStyle(PrimaryStyle()).disabled(model.isBusy).accessibilityIdentifier("unlockButton")
            if model.isBusy { ProgressView() }
        }.padding(28)
    }

    private func accountList(expanded: Bool) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("STILL.").font(.system(size: 15, weight: .medium)).tracking(4)
                Spacer()
                Button { route = .settings } label: { Image(systemName: "slider.horizontal.3").frame(width: 44, height: 44) }
                    .accessibilityLabel("settings.title")
            }
            ViewThatFits(in: .vertical) {
                VStack(alignment: .leading, spacing: 5) {
                    Text("home.title").font(.system(.largeTitle, design: .serif).weight(.medium))
                    Text("home.subtitle").font(.footnote).foregroundStyle(Theme.muted)
                }
                Text("home.title").font(.title2)
            }.frame(maxHeight: expanded ? 90 : 72, alignment: .topLeading)
            HStack {
                Image(systemName: "magnifyingglass").foregroundStyle(Theme.muted)
                TextField("home.search", text: $search).textInputAutocapitalization(.never)
            }.padding(12).background(Theme.soft, in: RoundedRectangle(cornerRadius: 13))
            if model.vault.visibleAccounts.isEmpty {
                ContentUnavailableView("home.empty", systemImage: "key", description: Text("home.emptyDetail"))
            } else {
                ScrollView {
                    LazyVStack(spacing: 11) {
                        ForEach(model.vault.search(search)) { account in
                            Button {
                                model.selectedID = account.id
                                if !expanded { copy(account) }
                            } label: { AccountCard(account: account, compact: expanded, selected: expanded && model.selectedID == account.id) }
                            .buttonStyle(.plain)
                            .contextMenu { Button("action.delete", role: .destructive) { model.delete(account.id) } }
                        }
                    }
                }.scrollIndicators(.hidden)
                if model.vault.search(search).isEmpty { Text("home.noResults").foregroundStyle(Theme.muted) }
            }
            Button { route = .settings } label: {
                Label(LocalizedStringKey(model.syncKey), systemImage: model.syncKey == "sync.complete" ? "checkmark.icloud" : "icloud")
                    .font(.caption).foregroundStyle(Theme.muted).frame(minHeight: 44)
            }
            HStack {
                Button { route = .migration } label: { Label("migration.short", systemImage: "iphone.gen3") }.font(.footnote)
                Spacer()
                Button { route = .add } label: { Image(systemName: "plus").frame(width: 49, height: 49).background(Theme.green, in: Circle()).foregroundStyle(Theme.paper) }
                    .accessibilityLabel("add.title").accessibilityIdentifier("addAccountButton")
                    .disabled(model.needsRecovery)
            }
        }.padding(.horizontal, 24).padding(.bottom, 15)
    }

    @ViewBuilder private var accountDetail: some View {
        if let account = model.selectedAccount {
            VStack(spacing: 24) {
                Text("code.title").font(.caption).tracking(3).foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
                ServiceMark(account: account).scaleEffect(1.3).padding(8)
                VStack(spacing: 5) { Text(account.displayName).font(.title2); Text(account.name).font(.footnote).foregroundStyle(Theme.muted) }
                CodeView(account: account, large: true)
                Button { copy(account) } label: { Label("code.copy", systemImage: "doc.on.doc").frame(maxWidth: 300) }.buttonStyle(PrimaryStyle())
                Text("code.hint").font(.caption).foregroundStyle(Theme.muted)
                Spacer(minLength: 0)
            }.padding(25)
        } else { ContentUnavailableView("code.choose", systemImage: "key") }
    }

    private func copy(_ account: OTPAccount) {
        do {
            let code = try TOTP.code(for: account, at: Date().timeIntervalSince1970)
            UIPasteboard.general.setItems([[UIPasteboard.typeAutomatic: code]], options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(30)])
            UIAccessibility.post(notification: .announcement, argument: String(localized: "code.copied", locale: locale))
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        } catch { model.errorKey = "error.code" }
    }
}

struct ServiceMark: View {
    let account: OTPAccount
    var body: some View {
        Text(String(account.displayName.prefix(1))).font(.system(size: 21, design: .serif))
            .frame(width: 38, height: 38).background(Theme.panel, in: RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.soft, lineWidth: 1))
    }
}

struct AccountCard: View {
    let account: OTPAccount
    let compact: Bool
    let selected: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 11) {
                ServiceMark(account: account)
                VStack(alignment: .leading, spacing: 3) {
                    Text(account.displayName).font(.subheadline.weight(.medium))
                    Text(account.name).font(.caption).foregroundStyle(Theme.muted).lineLimit(2)
                }
                Spacer(minLength: 0)
            }
            if !compact { CodeView(account: account, large: false) }
        }
        .frame(maxWidth: .infinity, alignment: .leading).padding(17)
        .background(selected ? Theme.soft : Theme.panel, in: RoundedRectangle(cornerRadius: 20))
        .privacySensitive()
    }
}

struct CodeView: View {
    let account: OTPAccount
    let large: Bool
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let code = try? TOTP.code(for: account, at: context.date.timeIntervalSince1970)
            let remaining = (try? TOTP.remaining(for: account, at: context.date.timeIntervalSince1970)) ?? 0
            HStack {
                Text(code.map { let split = $0.count / 2; return $0.prefix(split) + " " + $0.suffix(split) } ?? "—")
                    .font(.system(size: large ? 43 : 32, weight: .regular, design: .rounded)).monospacedDigit().tracking(2)
                    .minimumScaleFactor(0.65).lineLimit(1)
                if !large { Spacer(minLength: 8) }
                ZStack {
                    Circle().stroke(Theme.soft, lineWidth: 2)
                    Circle().trim(from: 0, to: CGFloat(remaining) / CGFloat(account.period)).stroke(Theme.green, style: StrokeStyle(lineWidth: 2, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text(remaining, format: .number).font(.system(size: 10)).monospacedDigit()
                }.frame(width: 29, height: 29).accessibilityLabel(Text("code.seconds \(remaining)"))
            }
        }.privacySensitive()
    }
}

struct PrimaryStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.subheadline.weight(.medium)).padding(16)
            .background(Theme.green.opacity(configuration.isPressed ? 0.75 : 1), in: RoundedRectangle(cornerRadius: 16))
            .foregroundStyle(Theme.paper)
    }
}
