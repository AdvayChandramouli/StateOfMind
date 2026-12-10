import Foundation

enum OllamaLifecycleError: Error, Equatable {
    case spawnFailed
    case pullFailed
}

protocol OllamaSpawnedProcess: AnyObject {
    func terminate()
}

protocol OllamaProcessRunning {
    func spawnServe() throws -> any OllamaSpawnedProcess
    func hasModel(_ name: String) throws -> Bool
    func pull(_ name: String) throws
}

/// Starts a local Ollama when nothing is listening, pulls the configured model if it is
/// absent, and on quit stops only a process this instance spawned.
final class OllamaLifecycle {
    private let model: String
    private let baseURL: URL
    private let runner: any OllamaProcessRunning
    private let isListening: () -> Bool
    private var spawnedProcess: (any OllamaSpawnedProcess)?

    convenience init(
        model: String = OllamaClient.defaultModel,
        baseURL: URL = URL(string: "http://127.0.0.1:11434")!)
    {
        self.init(
            model: model,
            baseURL: baseURL,
            runner: SystemOllamaProcessRunner(listenURL: baseURL),
            isListening: { OllamaPortProbe.isAcceptingConnections(at: baseURL) })
    }

    init(
        model: String,
        baseURL: URL,
        runner: any OllamaProcessRunning,
        isListening: @escaping () -> Bool)
    {
        self.model = model
        self.baseURL = baseURL
        self.runner = runner
        self.isListening = isListening
    }

    func ensureRunning() throws {
        guard isLocalEndpoint else { return }

        if spawnedProcess == nil, !isListening() {
            do {
                spawnedProcess = try runner.spawnServe()
            } catch let error as OllamaLifecycleError {
                throw error
            } catch {
                throw OllamaLifecycleError.spawnFailed
            }
        }

        try ensureModelPresent()
    }

    func stopIfStarted() {
        guard isLocalEndpoint else { return }
        spawnedProcess?.terminate()
        spawnedProcess = nil
    }

    // MARK: - Private

    private var isLocalEndpoint: Bool {
        guard let host = baseURL.host?.lowercased() else { return false }
        return host == "127.0.0.1" || host == "localhost"
    }

    private func ensureModelPresent() throws {
        let present = (try? runner.hasModel(model)) ?? false
        if present {
            return
        }
        do {
            try runner.pull(model)
        } catch let error as OllamaLifecycleError {
            throw error
        } catch {
            throw OllamaLifecycleError.pullFailed
        }
    }

    nonisolated deinit {}
}

// MARK: - Default process runner (unused by tests)

struct SystemOllamaProcessRunner: OllamaProcessRunning {
    var readyTimeout: TimeInterval = 8

    private let executableURL: URL?
    private let listenURL: URL

    init(listenURL: URL, executableURL: URL? = nil) {
        self.listenURL = listenURL
        self.executableURL = executableURL ?? Self.resolveExecutable()
    }

    func spawnServe() throws -> any OllamaSpawnedProcess {
        let process = try launch(arguments: ["serve"], waitUntilExit: false)
        let handle = LaunchedOllamaProcess(process: process)
        let deadline = Date().addingTimeInterval(readyTimeout)
        while Date() < deadline {
            if !process.isRunning {
                throw OllamaLifecycleError.spawnFailed
            }
            if OllamaPortProbe.isAcceptingConnections(at: listenURL) {
                return handle
            }
            Thread.sleep(forTimeInterval: 0.05)
        }
        handle.terminate()
        throw OllamaLifecycleError.spawnFailed
    }

    func hasModel(_ name: String) throws -> Bool {
        guard let process = try? launch(arguments: ["show", name], waitUntilExit: true) else {
            return false
        }
        return process.terminationStatus == 0
    }

    func pull(_ name: String) throws {
        let process = try launch(arguments: ["pull", name], waitUntilExit: true)
        guard process.terminationStatus == 0 else {
            throw OllamaLifecycleError.pullFailed
        }
    }

    private func launch(arguments: [String], waitUntilExit: Bool) throws -> Process {
        guard let executableURL else {
            throw waitUntilExit ? OllamaLifecycleError.pullFailed : OllamaLifecycleError.spawnFailed
        }
        let process = Process()
        process.executableURL = executableURL
        process.arguments = arguments
        process.standardOutput = Pipe()
        process.standardError = Pipe()
        do {
            try process.run()
        } catch {
            throw waitUntilExit ? OllamaLifecycleError.pullFailed : OllamaLifecycleError.spawnFailed
        }
        if waitUntilExit {
            process.waitUntilExit()
        }
        return process
    }

    private static func resolveExecutable() -> URL? {
        let candidates = [
            "/opt/homebrew/bin/ollama",
            "/usr/local/bin/ollama",
            "/usr/bin/ollama",
        ]
        let fileManager = FileManager.default
        guard let path = candidates.first(where: { fileManager.isExecutableFile(atPath: $0) }) else {
            return nil
        }
        return URL(fileURLWithPath: path)
    }
}

private final class LaunchedOllamaProcess: OllamaSpawnedProcess {
    private let process: Process

    init(process: Process) {
        self.process = process
    }

    func terminate() {
        guard process.isRunning else { return }
        process.terminate()
    }

    nonisolated deinit {}
}

enum OllamaPortProbe {
    static func isAcceptingConnections(at url: URL) -> Bool {
        guard let host = url.host, !host.isEmpty else { return false }
        let port = String(url.port ?? 11434)

        var hints = addrinfo(
            ai_flags: 0,
            ai_family: AF_UNSPEC,
            ai_socktype: SOCK_STREAM,
            ai_protocol: IPPROTO_TCP,
            ai_addrlen: 0,
            ai_canonname: nil,
            ai_addr: nil,
            ai_next: nil)
        var result: UnsafeMutablePointer<addrinfo>?
        guard getaddrinfo(host, port, &hints, &result) == 0, let addr = result else {
            return false
        }
        defer { freeaddrinfo(addr) }

        let sock = socket(addr.pointee.ai_family, addr.pointee.ai_socktype, addr.pointee.ai_protocol)
        guard sock >= 0 else { return false }
        defer { close(sock) }

        var timeout = timeval(tv_sec: 0, tv_usec: 250_000)
        _ = setsockopt(sock, SOL_SOCKET, SO_SNDTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        let code = connect(sock, addr.pointee.ai_addr, addr.pointee.ai_addrlen)
        return code == 0
    }
}
