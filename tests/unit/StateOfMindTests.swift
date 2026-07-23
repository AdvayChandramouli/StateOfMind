//
//  StateOfMindTests.swift
//  StateOfMindTests
//
//  Created by Advay Chandramouli on 7/22/26.
//

import Darwin
import Foundation
import XCTest
@testable import StateOfMind

func agentDebugLog(
    _ hypothesisId: String,
    _ location: String,
    _ message: String,
    data: [String: Any] = [:])
{
    let payload: [String: Any] = [
        "sessionId": "75a96d",
        "runId": "ci-pre-fix",
        "hypothesisId": hypothesisId,
        "location": location,
        "message": message,
        "data": data.merging(["pid": getpid()]) { current, _ in current },
        "timestamp": Int(Date().timeIntervalSince1970 * 1000),
    ]
    guard let encoded = try? JSONSerialization.data(withJSONObject: payload),
          let newline = "\n".data(using: .utf8)
    else {
        return
    }
    let path = ProcessInfo.processInfo.environment["STATEOFMIND_AGENT_DEBUG_LOG"]
        ?? "/Users/advaychandramouli/dev/projects/StateOfMind/.cursor/debug-75a96d.log"
    let descriptor = open(path, O_WRONLY | O_CREAT | O_APPEND, S_IRUSR | S_IWUSR)
    guard descriptor >= 0 else { return }
    encoded.withUnsafeBytes { _ = write(descriptor, $0.baseAddress, $0.count) }
    newline.withUnsafeBytes { _ = write(descriptor, $0.baseAddress, $0.count) }
    close(descriptor)
}

final class StateOfMindTests: XCTestCase {

    override func setUpWithError() throws {
        // Put setup code here. This method is called before the invocation of each test method in the class.
    }

    override func tearDownWithError() throws {
        // Put teardown code here. This method is called after the invocation of each test method in the class.
    }

    func testExample() {
        // This is an example of a functional test case.
        // Use XCTAssert and related functions to verify your tests produce the correct results.
        // Any test you write for XCTest can be annotated as throws and async.
        // Mark your test throws to produce an unexpected failure when your test encounters an uncaught error.
        // Mark your test async to allow awaiting for asynchronous code to complete. Check the results with assertions
        // afterwards.
        // XCTest Documentation
        // https://developer.apple.com/documentation/xctest
    }

    func testPerformanceExample() {
        // This is an example of a performance test case.
        measure {
            // Put the code you want to measure the time of here.
        }
    }

}
