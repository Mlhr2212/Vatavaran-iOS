// Views/Account/SignInForm.swift
// The email + password form shared by the Account sheet and the ghost-report
// sheet's sign-in prompt. Errors show inline under the fields (e.g. a wrong
// password); after a sign-up that needs email confirmation we swap to a
// "check your inbox" success card.

import SwiftUI

struct SignInForm: View {
    @Binding var session: AuthSession?
    var prompt: String?

    private enum Mode: String, CaseIterable { case signIn = "Sign in", create = "Create account" }

    @State private var mode: Mode = .signIn
    @State private var email = ""
    @State private var password = ""
    @State private var confirm = ""
    @State private var errorMessage: String?
    @State private var notice: String?
    @State private var confirmationEmail: String?
    @State private var isWorking = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let confirmationEmail {
                confirmationCard(email: confirmationEmail)
            } else {
                form
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Form

    private var form: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let prompt {
                Text(prompt)
                    .font(AppFont.body)
                    .foregroundStyle(Theme.muted)
            }

            Picker("Mode", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .onChange(of: mode) { errorMessage = nil; notice = nil }

            TextField("Email", text: $email)
                .keyboardType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.username)
                .font(AppFont.body)
                .padding(12)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .onChange(of: email) { errorMessage = nil; notice = nil }

            SecureField("Password", text: $password)
                .textContentType(mode == .create ? .newPassword : .password)
                .font(AppFont.body)
                .padding(12)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .onChange(of: password) { errorMessage = nil }

            if mode == .create {
                SecureField("Confirm password", text: $confirm)
                    .textContentType(.newPassword)
                    .font(AppFont.body)
                    .padding(12)
                    .background(Theme.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .onChange(of: confirm) { errorMessage = nil }
            }

            if let errorMessage {
                inlineMessage(errorMessage, icon: "exclamationmark.circle.fill", color: Theme.danger)
            }
            if let notice {
                inlineMessage(notice, icon: "checkmark.circle.fill", color: Theme.goodText)
            }

            Button(action: submit) {
                HStack(spacing: 8) {
                    if isWorking { ProgressView().tint(Color.white) }
                    Text(mode.rawValue).font(AppFont.body.weight(.semibold))
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .foregroundStyle(Color.white)
                .background(Theme.ink, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(!canSubmit || isWorking)
            .opacity(!canSubmit ? 0.45 : 1)

            Button("Forgot password?", action: resetPassword)
                .font(AppFont.secondary.weight(.semibold))
                .foregroundStyle(Theme.link)
        }
    }

    private var canSubmit: Bool {
        AuthService.isValidEmail(email)
            && AuthService.passwordProblem(password, confirm: mode == .create ? confirm : nil) == nil
    }

    private func inlineMessage(_ text: String, icon: String, color: Color) -> some View {
        Label(text, systemImage: icon)
            .font(AppFont.secondary)
            .foregroundStyle(color)
    }

    private func confirmationCard(email: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "envelope.badge")
                .font(.system(size: 26))
                .foregroundStyle(Theme.goodText)
                .accessibilityHidden(true)
            Text("Check your inbox")
                .font(AppFont.rowTitle)
                .foregroundStyle(Theme.ink)
            Text("Check your inbox at \(email) to confirm your account, then sign in.")
                .font(AppFont.secondary)
                .foregroundStyle(Theme.muted)
            Button("Back to sign in") {
                confirmationEmail = nil
                mode = .signIn
                password = ""
                confirm = ""
            }
            .font(AppFont.body.weight(.semibold))
            .foregroundStyle(Theme.link)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card(fill: Theme.goodBackground)
    }

    // MARK: Actions

    private func submit() {
        errorMessage = nil
        notice = nil
        isWorking = true
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        switch mode {
        case .signIn:
            AuthService.signIn(email: trimmedEmail, password: password) { result in
                isWorking = false
                switch result {
                case .success(let session): self.session = session
                case .failure(let error): errorMessage = APIError.message(for: error)
                }
            }
        case .create:
            AuthService.signUp(email: trimmedEmail, password: password) { result in
                isWorking = false
                switch result {
                case .success(.signedIn(let session)):
                    self.session = session
                case .success(.confirmationSent):
                    confirmationEmail = trimmedEmail
                case .failure(let error):
                    errorMessage = APIError.message(for: error)
                }
            }
        }
    }

    private func resetPassword() {
        errorMessage = nil
        notice = nil
        let trimmedEmail = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard AuthService.isValidEmail(trimmedEmail) else {
            errorMessage = "Enter your email above first."
            return
        }
        isWorking = true
        AuthService.sendPasswordReset(email: trimmedEmail) { result in
            isWorking = false
            switch result {
            case .success:
                notice = "We sent a reset link to \(trimmedEmail)."
            case .failure(let error):
                errorMessage = APIError.message(for: error)
            }
        }
    }
}
