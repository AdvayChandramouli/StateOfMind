import XCTest
@testable import StateOfMind

final class OllamaClientTests: XCTestCase {
    private var stubSession: URLSession!

    override func setUp() {
        super.setUp()
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [StubURLProtocol.self]
        stubSession = URLSession(configuration: config)
        StubURLProtocol.requestHandler = nil
    }

    override func tearDown() {
        StubURLProtocol.requestHandler = nil
        stubSession = nil
        super.tearDown()
    }

    func testClientParsesGenerateResponse() async throws {
        let innerJSON = """
        {"cleaned_text":"I've been feeling overwhelmed with work deadlines lately and I'm not sure if I can keep up.","sentiment_score":-0.6,"thematic_tags":["work_stress","burnout","uncertainty"],"is_high_risk":false}
        """
        let escapedInner = innerJSON
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        let envelopeData = try XCTUnwrap("""
        {"response":"\(escapedInner)","done":true}
        """.data(using: .utf8))

        StubURLProtocol.requestHandler = { request in
            XCTAssertEqual(request.httpMethod, "POST")
            XCTAssertEqual(request.url?.absoluteString, "http://127.0.0.1:11434/api/generate")

            let body = try Self.httpBody(from: request)
            let json = try JSONSerialization.jsonObject(with: body) as? [String: Any]
            XCTAssertEqual(json?["model"] as? String, "llama3.2")
            XCTAssertEqual(json?["stream"] as? Bool, false)
            XCTAssertEqual(json?["format"] as? String, "json")
            XCTAssertEqual(json?["system"] as? String, OllamaPrompt.system)
            XCTAssertEqual(json?["prompt"] as? String, "um like I feel stressed")

            let response = try HTTPURLResponse(
                url: XCTUnwrap(request.url),
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil)!
            return try (response, XCTUnwrap(envelopeData))
        }

        let client = OllamaClient(urlSession: stubSession)
        let analysis = try await client.analyze(rawTranscript: "um like I feel stressed")

        XCTAssertEqual(analysis.sentimentScore, -0.6, accuracy: 0.001)
        XCTAssertEqual(analysis.thematicTags, ["work_stress", "burnout", "uncertainty"])
        XCTAssertFalse(analysis.isHighRisk)
    }

    func testClientStripsMarkdownFencesFromResponse() async throws {
        let innerJSON = """
        {"cleaned_text":"Hello world.","sentiment_score":0.1,"thematic_tags":["gratitude"],"is_high_risk":false}
        """
        let fenced = "```json\n\(innerJSON)\n```"
        let escaped = fenced
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: "\\n")
        let envelopeData = try XCTUnwrap("""
        {"response":"\(escaped)","done":true}
        """.data(using: .utf8))

        StubURLProtocol.requestHandler = { request in
            let response = try HTTPURLResponse(
                url: XCTUnwrap(request.url),
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil)!
            return try (response, XCTUnwrap(envelopeData))
        }

        let client = OllamaClient(urlSession: stubSession)
        let analysis = try await client.analyze(rawTranscript: "hello")

        XCTAssertEqual(analysis.cleanedText, "Hello world.")
        XCTAssertEqual(analysis.thematicTags, ["gratitude"])
    }

    func testClientThrowsOnHTTPError() async {
        StubURLProtocol.requestHandler = { request in
            let response = try HTTPURLResponse(
                url: XCTUnwrap(request.url),
                statusCode: 500,
                httpVersion: nil,
                headerFields: nil)!
            return (response, Data())
        }

        let client = OllamaClient(urlSession: stubSession)
        do {
            _ = try await client.analyze(rawTranscript: "test")
            XCTFail("Expected HTTP error")
        } catch let error as OllamaClientError {
            if case let .httpError(code) = error {
                XCTAssertEqual(code, 500)
            } else {
                XCTFail("Unexpected OllamaClientError: \(error)")
            }
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }

    func testClientThrowsOnInvalidInnerJSON() async {
        StubURLProtocol.requestHandler = { request in
            let response = try HTTPURLResponse(
                url: XCTUnwrap(request.url),
                statusCode: 200,
                httpVersion: nil,
                headerFields: nil)!
            let data = """
            {"response":"not valid json","done":true}
            """.data(using: .utf8)!
            return (response, data)
        }

        let client = OllamaClient(urlSession: stubSession)
        do {
            _ = try await client.analyze(rawTranscript: "test")
            XCTFail("Expected decoding error")
        } catch is OllamaClientError {
            // expected
        } catch {
            XCTFail("Unexpected error: \(error)")
        }
    }
}

private final class StubURLProtocol: URLProtocol {
    nonisolated(unsafe) static var requestHandler: ((URLRequest) throws -> (HTTPURLResponse, Data))?

    override class func canInit(with request: URLRequest) -> Bool {
        true
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest {
        request
    }

    override func startLoading() {
        guard let handler = Self.requestHandler else {
            client?.urlProtocol(self, didFailWithError: URLError(.badServerResponse))
            return
        }
        do {
            let (response, data) = try handler(request)
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            client?.urlProtocol(self, didLoad: data)
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}

private extension OllamaClientTests {
    static func httpBody(from request: URLRequest) throws -> Data {
        if let body = request.httpBody {
            return body
        }
        if let stream = request.httpBodyStream {
            stream.open()
            defer { stream.close() }
            return try stream.readToEnd()
        }
        throw URLError(.badURL)
    }
}

private extension InputStream {
    func readToEnd() throws -> Data {
        var data = Data()
        let bufferSize = 4096
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while hasBytesAvailable {
            let read = read(buffer, maxLength: bufferSize)
            if read < 0 {
                throw streamError ?? URLError(.cannotOpenFile)
            }
            if read == 0 {
                break
            }
            data.append(buffer, count: read)
        }
        return data
    }
}
