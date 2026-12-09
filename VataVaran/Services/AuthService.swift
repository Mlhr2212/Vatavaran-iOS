// Services/AuthService.swift
// Supabase email auth: sign up, sign in, refresh, password reset, sign out.
// Email confirmation is on, so a new sign-up may return no session until the
// user taps the emailed link, which reopens the app at vatavaran://auth-callback.

import Foundation

/// What happened when the user tried to create an account.
enum SignUpOutcome {
    /// Confirmation is off or the user is already confirmed — we have a session.
    case signedIn(AuthSession)
    /// No session yet; the user must confirm their email first.
    case confirmationSent
}

nonisolated enum AuthService {

    // MARK: Sign up / sign in

    static func signUp(
        email: String,
        password: String,
        completion: @escaping @MainActor (Result<SignUpOutcome, Error>) -> Void
    ) {
        send(
            path: "/auth/v1/signup",
            method: "POST",
            query: [URLQueryItem(name: "redirect_to", value: SupabaseService.authRedirect)],
            body: ["email": email, "password": password]
        ) { result in
            completion(result.map { response in
                if let session = response.session { return .signedIn(session) }
                return .confirmationSent
            })
        }
    }

    static func signIn(
        email: String,
        password: String,
        completion: @escaping @MainActor (Result<AuthSession, Error>) -> Void
    ) {
        send(
            path: "/auth/v1/token",
            method: "POST",
            query: [URLQueryItem(name: "grant_type", value: "password")],
            body: ["email": email, "password": password]
        ) { result in
            completion(result.flatMap { response in
                guard let session = response.session else { return .failure(APIError.decoding) }
                return .success(session)
            })
        }
    }

    // MARK: Session lifecycle

    static func refresh(
        session: AuthSession,
        completion: @escaping @MainActor (Result<AuthSession, Error>) -> Void
    ) {
        send(
            path: "/auth/v1/token",
            method: "POST",
            query: [URLQueryItem(name: "grant_type", value: "refresh_token")],
            body: ["refresh_token": session.refreshToken]
        ) { result in
            completion(result.flatMap { response in
                guard var fresh = response.session else { return .failure(APIError.decoding) }
                if fresh.userID.isEmpty { fresh.userID = session.userID }
                if fresh.email == nil { fresh.email = session.email }
                return .success(fresh)
            })
        }
    }

    /// Returns the session as-is unless it expires within a minute, in which
    /// case it refreshes first. Call this before any authenticated request.
    static func validSession(
        _ session: AuthSession,
        completion: @escaping @MainActor (Result<AuthSession, Error>) -> Void
    ) {
        guard session.isExpiringSoon else {
            Task { @MainActor in completion(.success(session)) }
            return
        }
        refresh(session: session, completion: completion)
    }

    static func signOut(
        session: AuthSession,
        completion: @escaping @MainActor (Result<Void, Error>) -> Void
    ) {
        send(path: "/auth/v1/logout", method: "POST", body: [:], accessToken: session.accessToken) { result in
            completion(result.map { _ in () })
        }
    }

    // MARK: Password reset

    static func sendPasswordReset(
        email: String,
        completion: @escaping @MainActor (Result<Void, Error>) -> Void
    ) {
        send(
            path: "/auth/v1/recover",
            method: "POST",
            query: [URLQueryItem(name: "redirect_to", value: SupabaseService.authRedirect)],
            body: ["email": email]
        ) { result in
            completion(result.map { _ in () })
        }
    }

    static func updatePassword(
        session: AuthSession,
        newPassword: String,
        completion: @escaping @MainActor (Result<Void, Error>) -> Void
    ) {
        send(path: "/auth/v1/user", method: "PUT", body: ["password": newPassword],
             accessToken: session.accessToken) { result in
            completion(result.map { _ in () })
        }
    }

    // MARK: Callback URL

    /// Handles a vatavaran://auth-callback URL. The fragment carries tokens but
    /// no user, so we fetch GET /auth/v1/user to fill in id/email. `isRecovery`
    /// is true when the link was a password-reset link (type=recovery).
    static func completeCallback(
        _ url: URL,
        completion: @escaping @MainActor (Result<(session: AuthSession, isRecovery: Bool), Error>) -> Void
    ) {
        guard let callback = AuthSession.fromCallback(url) else { return }
        switch callback {
        case .error(let message):
            Task { @MainActor in
                completion(.failure(APIError.server(status: 400, code: nil, message: message)))
            }
        case .session(let partial, let type):
            send(path: "/auth/v1/user", method: "GET", accessToken: partial.accessToken) { result in
                switch result {
                case .success(let user):
                    var session = partial
                    session.userID = user.id ?? ""
                    session.email = user.email
                    completion(.success((session, type == "recovery")))
                case .failure(let error):
                    completion(.failure(error))
                }
            }
        }
    }

    private struct AuthUserResponse: Decodable {
        let id: String?
        let email: String?
    }

    // MARK: Validation helpers (pure, testable)

    /// A trimmed address with exactly one @ and a dot in the domain.
    static func isValidEmail(_ email: String) -> Bool {
        let trimmed = email.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.contains(" "), trimmed.filter({ $0 == "@" }).count == 1 else { return false }
        let parts = trimmed.split(separator: "@")
        guard parts.count == 2 else { return false }
        let domain = parts[1]
        return domain.contains(".") && !domain.hasPrefix(".") && !domain.hasSuffix(".")
            && !parts[0].isEmpty
    }

    /// Why a password can't be used, or nil when it's fine.
    static func passwordProblem(_ password: String, confirm: String? = nil) -> String? {
        if password.count < 6 {
            return "Password needs at least 6 characters."
        }
        if let confirm, password != confirm {
            return "Passwords don't match."
        }
        return nil
    }

    // MARK: Plumbing

    private static func send(
        path: String,
        method: String,
        query: [URLQueryItem] = [],
        body: [String: Any],
        accessToken: String? = nil,
        completion: @escaping @MainActor (Result<AuthTokenResponse, Error>) -> Void
    ) {
        do {
            let request = try SupabaseService.request(
                path, method: method, query: query,
                body: SupabaseService.jsonBody(body),
                accessToken: accessToken
            )
            HTTP.send(request) { result in
                completion(result.flatMap { data in
                    // Empty bodies (e.g. logout) decode as an empty response.
                    guard !data.isEmpty else { return .success(AuthTokenResponse.empty) }
                    guard let decoded = try? JSONDecoder().decode(AuthTokenResponse.self, from: data) else {
                        return .failure(APIError.decoding)
                    }
                    return .success(decoded)
                })
            }
        } catch {
            Task { @MainActor in completion(.failure(error)) }
        }
    }

    private static func send(
        path: String,
        method: String,
        accessToken: String? = nil,
        completion: @escaping @MainActor (Result<AuthUserResponse, Error>) -> Void
    ) {
        do {
            let request = try SupabaseService.request(path, method: method, accessToken: accessToken)
            HTTP.send(request) { result in
                completion(result.flatMap { data in
                    guard let decoded = try? JSONDecoder().decode(AuthUserResponse.self, from: data) else {
                        return .failure(APIError.decoding)
                    }
                    return .success(decoded)
                })
            }
        } catch {
            Task { @MainActor in completion(.failure(error)) }
        }
    }
}

private extension AuthTokenResponse {
    static let empty = AuthTokenResponse(
        accessToken: nil, refreshToken: nil, expiresIn: nil, expiresAtUnix: nil, user: nil
    )
}
