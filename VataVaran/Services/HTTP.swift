import Foundation

/// Things that can go wrong when we talk to a web service.
nonisolated enum APIError: Error, Equatable {
    case badURL
    case noData
    case decoding
    case badStatus(Int)
    case missingKey
    /// The server replied with an error JSON body (e.g. Supabase auth errors).
    case server(status: Int, code: String?, message: String?)

    /// A sentence we can show to the user.
    static func message(for error: Error) -> String {
        if let urlError = error as? URLError {
            switch urlError.code {
            case .notConnectedToInternet, .networkConnectionLost:
                return "You appear to be offline. Check your connection and try again."
            case .timedOut:
                return "The server took too long to answer. Try again in a moment."
            default:
                break
            }
        }
        if let apiError = error as? APIError {
            switch apiError {
            case .badStatus(let code):
                if code == 429 {
                    return "Too many requests right now. Wait a minute and try again."
                }
                return "The server returned an error (\(code))."
            case .server(let status, let code, let message):
                if code == "invalid_credentials" || message == "Invalid login credentials" {
                    return "That email and password don't match. Try again or reset your password."
                }
                if code == "email_not_confirmed" {
                    return "Confirm your email first — check your inbox for the link."
                }
                if code == "user_already_exists" || code == "email_exists" {
                    return "An account with this email already exists. Sign in instead."
                }
                if code == "weak_password" {
                    return message ?? "Choose a stronger password (at least 6 characters)."
                }
                if code == "over_email_send_rate_limit" || status == 429 {
                    return "Too many attempts. Wait a minute and try again."
                }
                if let message, !message.isEmpty {
                    return message
                }
                return "The server returned an error (\(status))."
            case .decoding:
                return "The data came back in a format we didn't expect."
            case .noData:
                return "No data is available for this location."
            case .badURL:
                return "Something went wrong building the request."
            case .missingKey:
                return "This feature needs an API key that isn't set up yet. Add it to Secrets.plist and try again."
            }
        }
        return "Something went wrong. Try again."
    }
}

/// One small helper for every web request in the app.
/// The network work happens in the background; `completion` always runs on the main thread,
/// so it is safe to change @State inside it.
nonisolated enum HTTP {
    static func get(
        _ url: URL,
        headers: [String: String] = [:],
        completion: @escaping @MainActor (Result<Data, Error>) -> Void
    ) {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }
        send(request, completion: completion)
    }

    /// Sends a prepared request. Non-2xx responses whose body is a JSON error
    /// (with a `msg`/`message`/`error_description` and/or `error_code`/`code`)
    /// fail with `APIError.server`; anything else non-2xx fails with `.badStatus`.
    static func send(
        _ request: URLRequest,
        completion: @escaping @MainActor (Result<Data, Error>) -> Void
    ) {
        var request = request
        if request.timeoutInterval <= 0 { request.timeoutInterval = 20 }

        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            let result: Result<Data, Error>
            if let error = error {
                result = .failure(error)
            } else if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                result = .failure(serverError(status: http.statusCode, body: data))
            } else if let data = data {
                result = .success(data)
            } else {
                result = .failure(APIError.noData)
            }
            Task { @MainActor in
                completion(result)
            }
        }
        task.resume()
    }

    /// Reads a Supabase-style error JSON body into `APIError.server`, falling
    /// back to `.badStatus` when the body carries nothing useful.
    private static func serverError(status: Int, body: Data?) -> APIError {
        guard let body,
              let json = try? JSONSerialization.jsonObject(with: body) as? [String: Any] else {
            return .badStatus(status)
        }
        func string(_ keys: [String]) -> String? {
            for key in keys {
                if let value = json[key] as? String, !value.isEmpty { return value }
            }
            return nil
        }
        let code = string(["error_code", "code"])
        let message = string(["msg", "message", "error_description"])
        guard code != nil || message != nil else { return .badStatus(status) }
        return .server(status: status, code: code, message: message)
    }
}
