import Foundation

enum OllamaClientError: Error, Equatable {
    case httpError(statusCode: Int)
    case invalidResponse
    case decodingFailed
}

protocol OllamaAnalyzing: Sendable {
    var model: String { get }
    func analyze(rawTranscript: String) async throws -> OllamaAnalysis
    func reflect(cleanedTranscript: String) async -> String
}

extension OllamaAnalyzing {
    var model: String {
        OllamaClient.defaultModel
    }

    func reflect(cleanedTranscript _: String) async -> String {
        ""
    }
}

struct OllamaClient {
    static let defaultModel = "llama3.2"
    static let defaultEndpoint = URL(string: "http://127.0.0.1:11434/api/generate")!

    let model: String
    let endpoint: URL
    let urlSession: URLSession

    init(
        model: String = OllamaClient.defaultModel,
        endpoint: URL = OllamaClient.defaultEndpoint,
        urlSession: URLSession = .shared)
    {
        self.model = model
        self.endpoint = endpoint
        self.urlSession = urlSession
    }

    func analyze(rawTranscript: String) async throws -> OllamaAnalysis {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        let body: [String: Any] = [
            "model": model,
            "system": OllamaPrompt.system,
            "prompt": rawTranscript,
            "stream": false,
            "format": "json",
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await urlSession.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw OllamaClientError.invalidResponse
        }
        guard (200 ... 299).contains(httpResponse.statusCode) else {
            throw OllamaClientError.httpError(statusCode: httpResponse.statusCode)
        }

        let envelope = try JSONDecoder().decode(OllamaGenerateResponse.self, from: data)
        let sanitized = Self.sanitizeJSONResponse(envelope.response)
        guard let innerData = sanitized.data(using: .utf8) else {
            throw OllamaClientError.decodingFailed
        }

        do {
            return try JSONDecoder().decode(OllamaAnalysis.self, from: innerData)
        } catch {
            throw OllamaClientError.decodingFailed
        }
    }

    func reflect(cleanedTranscript: String) async -> String {
        do {
            var request = URLRequest(url: endpoint)
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")

            let body: [String: Any] = [
                "model": model,
                "system": ReflectionPrompt.system,
                "prompt": cleanedTranscript,
                "stream": false,
            ]
            request.httpBody = try JSONSerialization.data(withJSONObject: body)

            let (data, response) = try await urlSession.data(for: request)

            guard let httpResponse = response as? HTTPURLResponse else {
                return ""
            }
            guard (200 ... 299).contains(httpResponse.statusCode) else {
                return ""
            }

            let envelope = try JSONDecoder().decode(OllamaGenerateResponse.self, from: data)
            return ReflectionPrompt.sanitize(envelope.response)
        } catch {
            return ""
        }
    }

    static func sanitizeJSONResponse(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if result.hasPrefix("```json") {
            result = String(result.dropFirst("```json".count))
        } else if result.hasPrefix("```") {
            result = String(result.dropFirst(3))
        }
        if result.hasSuffix("```") {
            result = String(result.dropLast(3))
        }
        return result.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

extension OllamaClient: OllamaAnalyzing {}

private struct OllamaGenerateResponse: Decodable {
    let response: String
}
