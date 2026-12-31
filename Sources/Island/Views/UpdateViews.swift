// Island by IMMRSV. CPAL-1.0: every copy keeps the IMMRSV logo and credit (LICENSE, Exhibit B).

import SwiftUI

/// Next to the gear, only while there is a newer version.
struct UpdateButton: View {
    private let updates = Updates.shared
    var body: some View {
        if let r = updates.available {
            Button { updates.install() } label: {
                HStack(spacing: 5) {
                    if updates.isInstalling { Spinner(color: .white).frame(width: 10, height: 10) }
                    Text(title).font(.system(size: 11, weight: .semibold)).fixedSize()
                }
                .foregroundStyle(.white).padding(.horizontal, 10).frame(height: 22)
                .background(Color.accentColor.opacity(updates.isInstalling ? 0.45 : 1), in: .capsule)
            }
            .buttonStyle(IslandButtonStyle(radius: 11)).disabled(updates.isInstalling)
            .hint(hint(r)).accessibilityLabel(updates.isInstalling ? "Installing the update" : "Update Island to version \(r.version)")
        }
    }
    private var title: String {
        switch updates.stage { case .installing: "Updating"; case .failed: "Try again"; default: "Update" }
    }
    private func hint(_ r: Release) -> String {
        switch updates.stage {
        case .installing: "A few seconds. Then Island starts again."
        case .failed(let why): why
        default: "Installs Island \(r.version) and starts it again. Takes a few seconds."
        }
    }
}

/// The red dot on the gear, and in Settings.
struct UpdateDot: View {
    var body: some View {
        if Updates.shared.available != nil {
            Circle().fill(.red).frame(width: 7, height: 7).accessibilityLabel("Update available")
        }
    }
}

/// In Settings, under General: which version this is, what is new, and the switch for the daily check.
struct UpdateSection: View {
    @Bindable private var s = Settings.shared
    private let updates = Updates.shared
    var body: some View {
        Section {
            LabeledContent {
                if updates.available != nil {
                    Button { updates.install() } label: {
                        HStack(spacing: 6) {
                            if updates.isInstalling { ProgressView().controlSize(.mini) }
                            Text(updates.isInstalling ? "Updating" : isFailed ? "Try again" : "Update")
                        }
                    }
                    .buttonStyle(.borderedProminent).disabled(updates.isInstalling)
                } else {
                    Button("Check now") { Task { await updates.check() } }.disabled(updates.stage == .checking)
                }
            } label: {
                HStack(spacing: 6) {
                    Text(updates.available.map { "Island \($0.version) is ready" } ?? "Island \(updates.current.version)")
                    UpdateDot()
                }
                status
            }
            Toggle(isOn: $s.checksUpdates) {
                Text("Check for updates once a day")
                Text("Asks GitHub, where Island is kept, for the number of the newest version. GitHub sees your IP address. Nothing is installed until you press Update.")
            }
        }
    }
    private var isFailed: Bool { if case .failed = updates.stage { true } else { false } }

    @ViewBuilder private var status: some View {
        if case .failed(let why) = updates.stage {
            Text(why).foregroundStyle(.red)
            Button("Open the website") { NSWorkspace.shared.open(Updates.page) }.buttonStyle(.link).font(.caption)
        } else if updates.isInstalling {
            Text("This takes a few seconds. Then Island starts again.")
        } else if let r = updates.available {
            if !r.news.isEmpty { Text(r.news) }
            Text("You have \(updates.current.version). Island starts again, so a running timer, the shelf and clipboard history begin anew.")
        } else if updates.stage == .checking {
            Text("Checking…")
        } else if let at = updates.checkedAt {
            Text("Up to date. Checked \(at.timeIntervalSinceNow > -60 ? "just now" : at.formatted(.relative(presentation: .named))).")
        } else {
            Text(s.checksUpdates ? "Not checked yet." : "Does not look for updates.")
        }
    }
}
