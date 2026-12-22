import Foundation
import Network
@testable import SidedoorClient
@testable import SidedoorKit
import SidedoorWire
import Testing

/// The command line's side and the app's side, talking over a real local connection.
struct ServerTests {
    /// A session file no other test uses.
    private let file = FileManager.default.temporaryDirectory
        .appendingPathComponent("SidedoorTests-\(UUID().uuidString)/session.json")

    /// A command reaches the store and the answer comes back.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `answers a command`() async throws {
        let store = try Fixture().store
        let server = try Server { await store.answer($0.command) }
        try await server.start(session: file)
        defer { server.stop() }
        let client = try Client(session: file)
        let title = String(repeating: "milk\n", count: 100_000)
        let applied = try await client.ask(.apply([Change(.insert, "Task", values: ["title": .string(title)])]))
        guard case .applied = applied, case let .page(page) = try await client.ask(.fetch(Query("Task"))) else {
            Issue.record("\(applied)")
            return
        }
        #expect(page.objects.first?.attributes["title"] == .string(title))
    }

    /// Only the current user can read the token.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `keeps the session private`() async throws {
        let server = try Server { _ in .refused("") }
        try await server.start(session: file)
        defer { server.stop() }
        let attributes = try FileManager.default.attributesOfItem(atPath: file.path)
        #expect(attributes[.posixPermissions] as? Int == 0o600)
    }

    /// A request without this launch's token never reaches the store.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `refuses a wrong token`() async throws {
        let server = try Server { _ in
            Issue.record("the command got through")
            return .refused("")
        }
        try await server.start(session: file)
        defer { server.stop() }
        try Session(port: Session(contentsOf: file).port, token: "guess").write(to: file)
        guard case let .refused(reason) = try await Client(session: file).ask(.overview) else {
            Issue.record("not refused")
            return
        }
        #expect(reason.contains("token"))
    }

    /// A request read after the asker gave up, as when an app comes back from the background, does nothing.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `ignores an expired request`() async throws {
        let server = try Server { _ in
            Issue.record("the command got through")
            return .refused("")
        }
        try await server.start(session: file)
        defer { server.stop() }
        let session = try Session(contentsOf: file)
        let port = try #require(NWEndpoint.Port(rawValue: session.port))
        let line = Line(NWConnection(host: "127.0.0.1", port: port, using: .tcp))
        try await line.open()
        try await line.send(Request(token: session.token, command: .overview, expires: .distantPast))
        guard case let .refused(reason) = try await line.receive(Reply.self) else {
            Issue.record("not refused")
            return
        }
        #expect(reason.contains("expired"))
    }

    /// Something that isn't Sidedoor's command line gets a refusal, and the server goes on.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `survives a stranger`() async throws {
        let server = try Server { _ in .refused("still here") }
        try await server.start(session: file)
        defer { server.stop() }
        let port = try #require(try NWEndpoint.Port(rawValue: Session(contentsOf: file).port))
        let line = Line(NWConnection(host: "127.0.0.1", port: port, using: .tcp))
        try await line.open()
        try await line.send("GET / HTTP/1.1")
        guard case .refused = try await line.receive(Reply.self) else {
            Issue.record("not refused")
            return
        }
        #expect(try await Client(session: file).ask(.overview) == .refused("still here"))
    }

    /// An app that has quit, or never opened, fails at once with what to do.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `says when the app isn't there`() async throws {
        #expect(throws: Client.Failure.self) { try Client(session: file) }
        let server = try Server { _ in .refused("") }
        try await server.start(session: file)
        server.stop()
        let client = try Client(session: file)
        try await Task.sleep(for: .milliseconds(200))
        let failure = await #expect(throws: Client.Failure.self) { try await client.ask(.overview) }
        #expect(failure?.message.contains("isn't running") == true)
    }

    /// An app stuck at a breakpoint can't hold the command line forever.
    ///
    /// - Throws: An error when the fixture, a store or a connection fails, which fails the test.
    @Test func `gives up on a stuck app`() async throws {
        let server = try Server { _ in
            try? await Task.sleep(for: .seconds(5))
            return .refused("")
        }
        try await server.start(session: file)
        defer { server.stop() }
        let client = try Client(session: file, patience: 0.2)
        let failure = await #expect(throws: Client.Failure.self) { try await client.ask(.overview) }
        #expect(failure?.message.contains("didn't answer") == true)
    }
}
