import Foundation

/// Groq (free tier) via the OpenAI-compatible Chat Completions API.
///
/// `llama-3.3-70b-versatile` was shut down on 16 Aug 2026, which is why
/// mnemonics stopped arriving. Groq's recommended replacement is
/// `openai/gpt-oss-120b` (supports strict JSON-schema output). If a model is
/// retired again, the next one in `models` is tried automatically.
class GroqService {
    static let shared = GroqService()
    private init() {}

    static let models = ["openai/gpt-oss-120b", "openai/gpt-oss-20b"]

    private var apiKey: String {
        if let path = Bundle.main.path(forResource: "Secrets", ofType: "plist"),
           let dict = NSDictionary(contentsOfFile: path) as? [String: Any],
           let key = dict["GROQ_API_KEY"] as? String, !key.isEmpty, key != "YOUR_API_KEY_HERE" {
            return key
        }
        return AuthManager.shared.groqKey
    }
    var hasKey: Bool { !apiKey.trimmingCharacters(in: .whitespaces).isEmpty }

    private let baseURL = "https://api.groq.com/openai/v1/chat/completions"

    /// Returns the raw JSON text produced by the model.
    func completeJSON(system: String, user: String, schemaName: String,
                      schema: [String: Any], temperature: Double = 0.8) async throws -> String {
        guard hasKey else { throw GeminiError.apiError("No Groq API key set.") }
        guard let url = URL(string: baseURL) else { throw GeminiError.invalidURL }

        var lastError: Error = GeminiError.unprocessableData
        for model in Self.models {
            // Strict schema first; plain JSON mode if the model rejects it.
            for strict in [true, false] {
                do {
                    return try await send(url: url, model: model, system: system, user: user,
                                          schemaName: schemaName, schema: schema,
                                          strict: strict, temperature: temperature)
                } catch GroqFailure.schemaUnsupported(let msg) {
                    lastError = GeminiError.apiError("Groq: \(msg)")
                    continue
                } catch GroqFailure.modelUnavailable(let msg) {
                    print("Groq model \(model) unavailable: \(msg)")
                    lastError = GeminiError.apiError("Groq: \(msg)")
                    break
                }
            }
        }
        throw lastError
    }

    private enum GroqFailure: Error {
        case schemaUnsupported(String)
        case modelUnavailable(String)
    }

    private func send(url: URL, model: String, system: String, user: String, schemaName: String,
                      schema: [String: Any], strict: Bool, temperature: Double) async throws -> String {
        var body: [String: Any] = [
            "model": model,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user]
            ],
            "temperature": temperature,
            "max_completion_tokens": 4096
        ]
        if strict {
            body["response_format"] = [
                "type": "json_schema",
                "json_schema": ["name": schemaName, "strict": true, "schema": schema]
            ]
        } else {
            body["response_format"] = ["type": "json_object"]
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 60
        request.addValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.addValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await URLSession.shared.data(for: request)

        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            let errorBody = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
            let errorObj = errorBody["error"] as? [String: Any] ?? [:]
            let errorMsg = (errorObj["message"] as? String) ?? "HTTP \(http.statusCode)"
            let code = (errorObj["code"] as? String) ?? ""
            print("Groq API error (\(http.statusCode)) [\(model)]: \(errorMsg)")

            if http.statusCode == 429 {
                throw GeminiError.rateLimited(retryAfter: extractRetryDelay(from: errorMsg))
            }
            if http.statusCode == 404 || code.contains("decommissioned") || code.contains("model_not_found")
                || errorMsg.lowercased().contains("decommissioned") || errorMsg.lowercased().contains("does not exist") {
                throw GroqFailure.modelUnavailable(errorMsg)
            }
            if http.statusCode == 400 && strict {
                throw GroqFailure.schemaUnsupported(errorMsg)
            }
            throw GeminiError.apiError("Groq: \(errorMsg)")
        }

        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let content = (choices.first?["message"] as? [String: Any])?["content"] as? String,
              !content.isEmpty else {
            print("Groq parse error – raw response: \(String(data: data, encoding: .utf8) ?? "no body")")
            throw GeminiError.unprocessableData
        }
        return content
    }

    private func extractRetryDelay(from message: String) -> String {
        // Groq messages say "Please try again in 10.5s" or "try again in 1m30s"
        if let range = message.range(of: #"in [\d.]+m?[\d.]*s?"#, options: .regularExpression) {
            return String(message[range]).replacingOccurrences(of: "in ", with: "")
        }
        return "a moment"
    }
}
