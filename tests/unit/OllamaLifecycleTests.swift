import XCTest
@testable import StateOfMind

final class OllamaLifecycleTests: XCTestCase {
    private let localURL = URL(string: "http://127.0.0.1:11434")!
    private let localhostURL = URL(string: "http://localhost:11434")!
    private let remoteURL = URL(string: "http://example.com:11434")!

    func testAlreadyRunningDoesNotSpawnAndStopLeavesItAlone() throws {
        let runner = FakeOllamaRunner(presentModels: ["llama3.2"])
        let lifecycle = OllamaLifecycle(
            model: "llama3.2",
            baseURL: localURL,
            runner: runner,
            isListening: { true })

        try lifecycle.ensureRunning()
        XCTAssertEqual(runner.spawnCount, 0)
        XCTAssertEqual(runner.pullCount, 0)

        lifecycle.stopIfStarted()
        XCTAssertEqual(runner.terminatedCount, 0)
    }

    func testSpawnsWhenNothingIsListeningAndStopTerminatesOnlyOurs() throws {
        let runner = FakeOllamaRunner(presentModels: ["llama3.2"])
        let lifecycle = OllamaLifecycle(
            model: "llama3.2",
            baseURL: localURL,
            runner: runner,
            isListening: { false })

        try lifecycle.ensureRunning()
        try lifecycle.ensureRunning()
        XCTAssertEqual(runner.spawnCount, 1)
        XCTAssertEqual(runner.pullCount, 0)
        XCTAssertEqual(runner.processes.count, 1)
        XCTAssertEqual(runner.processes[0].terminateCount, 0)

        lifecycle.stopIfStarted()
        XCTAssertEqual(runner.processes[0].terminateCount, 1)
        XCTAssertEqual(runner.terminatedCount, 1)

        lifecycle.stopIfStarted()
        XCTAssertEqual(runner.processes[0].terminateCount, 1)
        XCTAssertEqual(runner.terminatedCount, 1)
    }

    func testLocalhostHostIsManagedLikeLoopback() throws {
        let runner = FakeOllamaRunner(presentModels: ["llama3.2"])
        let lifecycle = OllamaLifecycle(
            model: "llama3.2",
            baseURL: localhostURL,
            runner: runner,
            isListening: { false })

        try lifecycle.ensureRunning()
        XCTAssertEqual(runner.spawnCount, 1)

        lifecycle.stopIfStarted()
        XCTAssertEqual(runner.terminatedCount, 1)
    }

    func testRemoteURLIsANoOpForEnsureAndStop() throws {
        let runner = FakeOllamaRunner(presentModels: [])
        var listeningChecks = 0
        let lifecycle = OllamaLifecycle(
            model: "llama3.2",
            baseURL: remoteURL,
            runner: runner,
            isListening: {
                listeningChecks += 1
                return false
            })

        try lifecycle.ensureRunning()
        lifecycle.stopIfStarted()
        lifecycle.stopIfStarted()

        XCTAssertEqual(runner.spawnCount, 0)
        XCTAssertEqual(runner.pullCount, 0)
        XCTAssertEqual(runner.terminatedCount, 0)
        XCTAssertEqual(listeningChecks, 0)
    }

    func testPullFailureSurfacesTypedError() {
        let runner = FakeOllamaRunner(presentModels: [])
        runner.pullShouldFail = true
        let lifecycle = OllamaLifecycle(
            model: "llama3.2",
            baseURL: localURL,
            runner: runner,
            isListening: { true })

        XCTAssertThrowsError(try lifecycle.ensureRunning()) { error in
            XCTAssertEqual(error as? OllamaLifecycleError, .pullFailed)
        }
        XCTAssertEqual(runner.spawnCount, 0)
        XCTAssertEqual(runner.pullCount, 1)
        XCTAssertEqual(runner.pulledModels, ["llama3.2"])
    }

    func testAbsentModelIsPulledWhenLocalServerIsUp() throws {
        let runner = FakeOllamaRunner(presentModels: [])
        let lifecycle = OllamaLifecycle(
            model: "llama3.2",
            baseURL: localURL,
            runner: runner,
            isListening: { true })

        try lifecycle.ensureRunning()
        XCTAssertEqual(runner.spawnCount, 0)
        XCTAssertEqual(runner.pullCount, 1)
        XCTAssertEqual(runner.pulledModels, ["llama3.2"])
        XCTAssertTrue(runner.presentModels.contains("llama3.2"))
    }

    func testSpawnFailureSurfacesTypedError() {
        let runner = FakeOllamaRunner(presentModels: ["llama3.2"])
        runner.spawnShouldFail = true
        let lifecycle = OllamaLifecycle(
            model: "llama3.2",
            baseURL: localURL,
            runner: runner,
            isListening: { false })

        XCTAssertThrowsError(try lifecycle.ensureRunning()) { error in
            XCTAssertEqual(error as? OllamaLifecycleError, .spawnFailed)
        }
        XCTAssertEqual(runner.spawnCount, 0)

        lifecycle.stopIfStarted()
        XCTAssertEqual(runner.terminatedCount, 0)
    }
}

private final class FakeOllamaRunner: OllamaProcessRunning {
    var presentModels: Set<String>
    var pullShouldFail = false
    var spawnShouldFail = false
    var spawnCount = 0
    var pullCount = 0
    var pulledModels: [String] = []
    private(set) var processes: [FakeSpawnedProcess] = []

    var terminatedCount: Int {
        processes.reduce(0) { $0 + $1.terminateCount }
    }

    init(presentModels: Set<String>) {
        self.presentModels = presentModels
    }

    func spawnServe() throws -> any OllamaSpawnedProcess {
        if spawnShouldFail {
            throw OllamaLifecycleError.spawnFailed
        }
        spawnCount += 1
        let process = FakeSpawnedProcess()
        processes.append(process)
        return process
    }

    func hasModel(_ name: String) throws -> Bool {
        presentModels.contains(name)
    }

    func pull(_ name: String) throws {
        pullCount += 1
        pulledModels.append(name)
        if pullShouldFail {
            throw OllamaLifecycleError.pullFailed
        }
        presentModels.insert(name)
    }
}

private final class FakeSpawnedProcess: OllamaSpawnedProcess {
    private(set) var terminateCount = 0

    func terminate() {
        terminateCount += 1
    }
}
