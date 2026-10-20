import Foundation

enum GeminiError: Error, LocalizedError {
    case invalidURL
    case networkError(Error)
    case unprocessableData
    case apiError(String)
    case rateLimited(retryAfter: String)   // 429 – includes human-readable wait time

    var errorDescription: String? {
        switch self {
        case .invalidURL:              return "The URL provided was invalid."
        case .networkError(let e):     return "Network error: \(e.localizedDescription)"
        case .unprocessableData:       return "Failed to process the AI response."
        case .apiError(let msg):       return "API Error: \(msg)"
        case .rateLimited(let after):  return "Rate limit hit. Please retry after \(after)."
        }
    }
}

/// Google Gemini (free tier) — used when Groq has no key or is rate-limited.
///
/// `gemini-2.0-flash` was shut down on 1 June 2026. `gemini-flash-latest` is
/// Google's alias that always points at the current Flash model, so this won't
/// break again on the next retirement; `gemini-2.5-flash` is a fallback.
class GeminiService {
    static let shared = GeminiService()
    private init() {}

    static let models = ["gemini-flash-latest", "gemini-2.5-flash"]

    private var apiKey: String {
        if let path = Bundle.main.path(forResource: "Secrets", ofType: "plist"),
           let dict = NSDictionary(contentsOfFile: path) as? [String: Any],
           let key = dict["GEMINI_API_KEY"] as? String, !key.isEmpty, key != "YOUR_API_KEY_HERE" {
            return key
        }
        return AuthManager.shared.geminiKey
    }
    var hasKey: Bool { !apiKey.trimmingCharacters(in: .whitespaces).isEmpty }

    /// Returns the raw JSON text produced by the model.
    func completeJSON(system: String, user: String, schema: [String: Any],
                      temperature: Double = 0.8) async throws -> String {
        guard hasKey else { throw GeminiError.apiError("No Gemini API key set.") }
        var lastError: Error = GeminiError.unprocessableData
        for model in Self.models {
            do {
                return try await send(model: model, system: system, user: user,
                                      schema: schema, temperature: temperature)
            } catch let error as GeminiError {
                if case .apiError(let msg) = error, msg.hasPrefix("404") {
                    print("Gemini model \(model) unavailable, trying next")
                    lastError = error
                    continue
                }
                throw error
            }
        }
        throw lastError
    }

    private func send(model: String, system: String, user: String,
                      schema: [String: Any], temperature: Double) async throws -> String {
        guard let url = URL(string: "https://generativelanguage.googleapis.com/v1beta/models/\(model):generateContent") else {
            throw GeminiError.invalidURL
        }

        let body: [String: Any] = [
            "systemInstruction": ["parts": [["text": system]]],
            "contents": [["role": "user", "parts": [["text": user]]]],
            "generationConfig": [
                "responseMimeType": "application/json",
                "responseSchema": schema,
                "temperature": temperature
            ]
        ]

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.addValue(apiKey, forHTTPHeaderField: "x-goog-api-key")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)
        let statusCode = (response as? HTTPURLResponse)?.statusCode ?? 0

        guard (200...299).contains(statusCode) else {
            let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
            let errorObj = json?["error"] as? [String: Any]
            if statusCode == 429 {
                var retryAfter = "a moment"
                if let details = errorObj?["details"] as? [[String: Any]] {
                    for detail in details {
                        if let delay = detail["retryDelay"] as? String { retryAfter = delay; break }
                        if let metadata = detail["metadata"] as? [String: Any],
                           let delay = metadata["retryDelay"] as? String { retryAfter = delay; break }
                    }
                }
                throw GeminiError.rateLimited(retryAfter: retryAfter)
            }
            let message = errorObj?["message"] as? String ?? "HTTP \(statusCode)"
            throw GeminiError.apiError("\(statusCode) \(message)")
        }

        guard let jsonObject = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = jsonObject["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]] else {
            throw GeminiError.unprocessableData
        }
        // Thinking models can return several parts; the answer is the non-thought text.
        let text = parts
            .filter { ($0["thought"] as? Bool) != true }
            .compactMap { $0["text"] as? String }
            .joined()
        guard !text.isEmpty else { throw GeminiError.unprocessableData }
        return text
    }
}
