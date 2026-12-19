import SwiftUI
import NXCore
import NXLauncher

/// The console mode's question when iCloud Drive holds the cloud's save in conflict (CloudSaveGate.swift): one large button per
/// copy iCloud kept, with the device that wrote it, when its save was made and its size. A press keeps that copy (the others go to
/// this Mac's backups) and the check runs again. B, the close button and Cancel leave the game unstarted.
struct ConsoleCloudVersionsView: View {
    let question: CloudVersionsQuestion
    let lang: Lang
    let compact: Bool
    let keep: (String) -> Void
    let cancel: () -> Void

    static let scope = "console.cloudVersions"
    /// The button the controller starts on: the copy the file shows now (the copies not kept stay in the backups).
    static let firstFocus = "console.cloudVersions.0"

    private func t(_ key: String) -> String { L10n.string(key, lang) }

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 14 : 18) {
            Text(question.gameName).font(.manrope(compact ? 19 : 24, .semibold)).foregroundStyle(.white)
            Text(String(format: t("cloudCheck.versions.note"), question.gameName)).font(.manrope(compact ? 18 : 22)).fixedSize(horizontal: false, vertical: true)
            if let failure = question.failure {
                Text(failure).font(.manrope(compact ? 14 : 17)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            ForEach(Array(question.versions.enumerated()), id: \.element.id) { index, version in
                button(version, id: "console.cloudVersions.\(index)")
            }
            Text(t("cloudCheck.versions.kept")).font(.manrope(compact ? 14 : 17)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 12)
            Button(action: cancel) {
                Text(t("cloudCheck.cancel")).font(.manrope(21, .semibold)).foregroundStyle(.white.opacity(0.85))
                    .frame(maxWidth: .infinity, minHeight: 60).background(.white.opacity(0.08), in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(.plain).padTarget("console.cloudVersions.cancel", scope: Self.scope, activate: cancel)
        }
        .padding(.horizontal, compact ? 24 : 40).padding(.bottom, compact ? 24 : 40)
    }

    private func button(_ version: CloudFileVersion, id: String) -> some View {
        let title = CloudSaveText.versionTitle(version, t)
        let detail = CloudSaveText.versionDetail(version, t, lang: lang.code)
        let action = { keep(version.id) }
        return Button(action: action) {
            HStack(spacing: 18) {
                Image(systemName: CloudSaveText.versionSymbol(version)).font(.system(size: compact ? 22 : 26, weight: .medium)).frame(width: 34)
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.manrope(compact ? 19 : 23, .bold)).fixedSize(horizontal: false, vertical: true)
                    Text(detail).font(.manrope(compact ? 14 : 17)).opacity(0.75).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(.white)
            .padding(.horizontal, 22).padding(.vertical, compact ? 16 : 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LauncherPalette.surface, in: RoundedRectangle(cornerRadius: 16))   // no copy is the default: the others become backups
            .contentShape(RoundedRectangle(cornerRadius: 16))
        }
        .buttonStyle(.plain).padTarget(id, scope: Self.scope, radius: 16, activate: action)
        .accessibilityLabel(title).accessibilityHint(detail)
    }
}
