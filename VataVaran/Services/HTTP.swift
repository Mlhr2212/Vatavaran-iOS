import Foundation

/// Things that can go wrong when we talk to a web service.
nonisolated enum APIError: Error {
    case badURL
    case noData
    case decoding
    case badStatus(Int)
    case missingKey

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
        request.timeoutInterval = 20
        for (name, value) in headers {
            request.setValue(value, forHTTPHeaderField: name)
        }

        let task = URLSession.shared.dataTask(with: request) { data, response, error in
            let result: Result<Data, Error>
            if let error = error {
                result = .failure(error)
            } else if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                result = .failure(APIError.badStatus(http.statusCode))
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
}
