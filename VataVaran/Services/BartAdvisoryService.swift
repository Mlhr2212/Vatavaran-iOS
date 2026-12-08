// Services/BartAdvisoryService.swift
// BART system advisories ("BSA" = BART Service Advisory), from BART's public API.
//
// Endpoint: https://api.bart.gov/api/bsa.aspx?cmd=bsa&json=y&key=KEY
// Key:      BART's public demo key (shared with BartService).
// Behavior: returns [] when BART reports no delays, so the screen shows a calm
//           "no advisories" state rather than an error.

import Foundation

enum BartAdvisoryService {
    static func fetch(completion: @escaping @MainActor (Result<[TransitAlert], Error>) -> Void) {
        var components = URLComponents(string: "https://api.bart.gov/api/bsa.aspx")
        components?.queryItems = [
            URLQueryItem(name: "cmd", value: "bsa"),
            URLQueryItem(name: "json", value: "y"),
            URLQueryItem(name: "key", value: BartService.demoKey)
        ]
        guard let url = components?.url else {
            completion(.failure(APIError.badURL))
            return
        }

        HTTP.get(url) { result in
            switch result {
            case .failure(let error):
                completion(.failure(error))
            case .success(let data):
                do {
                    let decoded = try JSONDecoder().decode(BsaRaw.self, from: data)
                    completion(.success(alerts(from: decoded)))
                } catch {
                    completion(.failure(APIError.decoding))
                }
            }
        }
    }

    private static func alerts(from raw: BsaRaw) -> [TransitAlert] {
        var result: [TransitAlert] = []
        for (index, item) in (raw.root.bsa ?? []).enumerated() {
            // BART returns a single "NONE" entry when all is well; skip it.
            if item.type?.uppercased() == "NONE" { continue }
            let text = item.description?.value.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if text.isEmpty || text.localizedCaseInsensitiveContains("No delays") { continue }
            result.append(
                TransitAlert(
                    id: "bart-\(index)",
                    source: "BART",
                    title: (item.type ?? "Advisory").capitalized,
                    message: text,
                    isSevere: item.type?.uppercased() == "DELAY"
                )
            )
        }
        return result
    }
}

// MARK: - Raw BART advisory response

private struct BsaRaw: Decodable {
    let root: Root
    struct Root: Decodable { let bsa: [Bsa]? }
    struct Bsa: Decodable {
        let type: String?
        let description: CDATAString?
    }
}

/// BART wraps text as either a plain string or an object like {"#cdata-section": "…"}.
/// This accepts both.
private struct CDATAString: Decodable {
    let value: String

    enum CodingKeys: String, CodingKey { case cdata = "#cdata-section" }

    init(from decoder: Decoder) throws {
        if let single = try? decoder.singleValueContainer(), let string = try? single.decode(String.self) {
            value = string
        } else if let keyed = try? decoder.container(keyedBy: CodingKeys.self) {
            value = (try? keyed.decode(String.self, forKey: .cdata)) ?? ""
        } else {
            value = ""
        }
    }
}
