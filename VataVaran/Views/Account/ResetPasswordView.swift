// Views/Account/ResetPasswordView.swift
// Shown when the app reopens from a password-reset email link. The callback URL
// carried a recovery session; here the user picks a new password.

import SwiftUI

struct ResetPasswordView: View {
    @Binding var session: AuthSession?
    let recoverySession: AuthSession
    @Environment(\.dismiss) private var dismiss

    @State private var password = ""
    @State private var confirm = ""
    @State private var errorMessage: String?
    @State private var isWorking = false
    @State private var updated = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Choose a new password")
                        .font(AppFont.sectionTitle)
                        .foregroundStyle(Theme.ink)
                    Text("You opened a password reset link. Enter a new password below.")
                        .font(AppFont.secondary)
                        .foregroundStyle(Theme.muted)

                    if updated {
                        Label("Password updated", systemImage: "checkmark.circle.fill")
                            .font(AppFont.body.weight(.semibold))
                            .foregroundStyle(Theme.goodText)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .card(fill: Theme.goodBackground)
                    } else {
                        SecureField("New password", text: $password)
                            .textContentType(.newPassword)
                            .font(AppFont.body)
                            .padding(12)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .onChange(of: password) { errorMessage = nil }
                        SecureField("Confirm new password", text: $confirm)
                            .textContentType(.newPassword)
                            .font(AppFont.body)
                            .padding(12)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .onChange(of: confirm) { errorMessage = nil }

                        if let errorMessage {
                            Label(errorMessage, systemImage: "exclamationmark.circle.fill")
                                .font(AppFont.secondary)
                                .foregroundStyle(Theme.danger)
                        }

                        Button(action: submit) {
                            HStack(spacing: 8) {
                                if isWorking { ProgressView().tint(Color.white) }
                                Text("Update password").font(AppFont.body.weight(.semibold))
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .foregroundStyle(Color.white)
                            .background(Theme.ink, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .buttonStyle(.plain)
                        .disabled(AuthService.passwordProblem(password, confirm: confirm) != nil || isWorking)
                        .opacity(AuthService.passwordProblem(password, confirm: confirm) != nil ? 0.45 : 1)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .background(Theme.background)
            .navigationTitle("Reset password")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .tint(Theme.link)
    }

    private func submit() {
        guard AuthService.passwordProblem(password, confirm: confirm) == nil else { return }
        errorMessage = nil
        isWorking = true
        AuthService.updatePassword(session: recoverySession, newPassword: password) { result in
            isWorking = false
            switch result {
            case .success:
                session = recoverySession
                updated = true
            case .failure(let error):
                errorMessage = APIError.message(for: error)
            }
        }
    }
}
