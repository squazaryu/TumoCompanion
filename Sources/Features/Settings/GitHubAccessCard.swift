import SwiftUI
import UIKit

struct GitHubAccessCard: View {
    @ObservedObject var auth: GitHubAuthStore
    @Environment(\.openURL) private var openURL
    @State private var codeCopied = false

    var body: some View {
        SectionCard(title: "GitHub access", systemImage: "link.circle") {
            if let account = auth.account {
                connectedContent(account)
            } else if let authorization = auth.pendingAuthorization {
                authorizationContent(authorization)
            } else {
                disconnectedContent
            }

            if let error = auth.errorMessage {
                Label(error, systemImage: "exclamationmark.triangle")
                    .font(.footnote)
                    .foregroundStyle(.primary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("github-auth-error")
            }
        }
        .task { await auth.restoreSession() }
        .onReceive(NotificationCenter.default.publisher(for: .githubCredentialInvalidated)) { _ in
            auth.credentialWasInvalidated()
        }
    }

    private func connectedContent(_ account: GitHubAccount) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AdaptivePair(spacing: 10) {
                Label("@\(account.login)", systemImage: "person.crop.circle.badge.checkmark")
                    .fontWeight(.medium)
                    .fixedSize(horizontal: false, vertical: true)
            } trailing: {
                StatusPill(text: "Connected", color: Theme.success, systemImage: "checkmark.circle.fill")
            }
            .accessibilityIdentifier("github-auth-connected")

            if let rate = auth.rateLimit {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(rate.remaining.formatted()) of \(rate.limit.formatted()) GitHub requests left")
                        .font(.footnote.weight(.medium))
                        .fixedSize(horizontal: false, vertical: true)
                    Text("Resets at \(rate.resetAt.formatted(date: .omitted, time: .shortened))")
                        .settingsDescription()
                }
                .accessibilityIdentifier("github-auth-rate-limit")
            }

            Text("Firmware, FW Packages, Community apps and ESP32 catalogs now share your authenticated GitHub allowance. TumoCompanion requests no repository permissions.")
                .settingsDescription()

            AdaptivePair(spacing: 10) {
                Button {
                    Task { await auth.restoreSession(force: true) }
                } label: {
                    Label("Refresh", systemImage: "arrow.clockwise")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
                .disabled(auth.isWorking)
            } trailing: {
                Button(role: .destructive) {
                    auth.signOut()
                } label: {
                    Label("Disconnect", systemImage: "rectangle.portrait.and.arrow.right")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }
        }
    }

    private func authorizationContent(_ authorization: GitHubDeviceAuthorization) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            AdaptivePair {
                VStack(alignment: .leading, spacing: 3) {
                    Text("One-time code")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Text(authorization.userCode)
                        .font(.system(.title3, design: .monospaced, weight: .semibold))
                        .fixedSize(horizontal: false, vertical: true)
                        .speechSpellsOutCharacters()
                        .textSelection(.enabled)
                        .accessibilityIdentifier("github-auth-user-code")
                }
            } trailing: {
                Button {
                    UIPasteboard.general.string = authorization.userCode
                    codeCopied = true
                } label: {
                    Label(codeCopied ? "Copied" : "Copy", systemImage: codeCopied ? "checkmark" : "doc.on.doc")
                }
                .buttonStyle(.bordered)
                .controlSize(.large)
            }

            Text("Open GitHub, enter this code and approve TumoCompanion. The code expires at \(authorization.expiresAt.formatted(date: .omitted, time: .shortened)).")
                .settingsDescription()

            PillButton(title: "Open GitHub", systemImage: "safari") {
                UIPasteboard.general.string = authorization.userCode
                codeCopied = true
                openURL(authorization.verificationURL)
            }
            .accessibilityIdentifier("github-auth-open")

            AdaptivePair {
                HStack(spacing: 8) {
                    ProgressView().controlSize(.small).accessibilityHidden(true)
                    Text("Waiting for GitHub approval…").settingsDescription()
                }
            } trailing: {
                Button { auth.cancelSignIn() } label: {
                    Text("Cancel").frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Cancel GitHub sign-in")
            }
        }
    }

    private var disconnectedContent: some View {
        VStack(alignment: .leading, spacing: 12) {
            AdaptivePair(spacing: 10) {
                Label(
                    auth.hasStoredCredential ? "Checking stored account" : "Anonymous GitHub access",
                    systemImage: auth.hasStoredCredential ? "person.crop.circle.badge.clock" : "person.crop.circle"
                )
                .fixedSize(horizontal: false, vertical: true)
            } trailing: {
                StatusPill(
                    text: auth.hasStoredCredential ? "Checking" : "60 / hour",
                    color: auth.hasStoredCredential ? Theme.accent : .secondary
                )
            }

            Text("Anonymous requests share an IP limit of 60 per hour. Signing in gives your account a separate allowance of 5,000 requests per hour.")
                .settingsDescription()

            if auth.isWorking {
                HStack(spacing: 8) {
                    ProgressView()
                    Text("Contacting GitHub…")
                        .settingsDescription()
                }
            } else {
                PillButton(title: "Sign in with GitHub", systemImage: "person.badge.key") {
                    Task { await auth.startSignIn() }
                }
                .disabled(!auth.isConfigured)
                .accessibilityIdentifier("github-auth-sign-in")
            }

            Text("The OAuth token stays in the iOS Keychain, is never copied to Flipper and is removed locally when you disconnect.")
                .settingsDescription()
        }
    }
}
