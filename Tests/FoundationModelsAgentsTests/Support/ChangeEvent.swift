import FoundationModelsExtras
import Testing

@testable import FoundationModelsAgents

/// One event of the `changes` or the `scheduleChanges` subscription of the
/// `agents` endpoint, read from a response, and the reads of the endpoint that
/// give the events.
///
/// ``AgentsGraphChangesTests`` and ``AgentsToolWriteTests`` read the change
/// log of a registry through these helpers. Thus the two suites read the
/// cursor and the events with one copy of the GraphQL documents.
struct ChangeEvent {
    /// The selection of each field of an `AgentChange` or a `ScheduleChange`.
    static let eventFields = "cursor at added changed removed"

    /// The response key of the `changes` subscription.
    static let changesKey = "changes"

    /// The response key of the root `cursor` of the agents.
    static let cursorKey = "cursor"

    /// The response key of the `scheduleChanges` subscription.
    static let scheduleChangesKey = "scheduleChanges"

    /// The response key of the root `scheduleCursor`.
    static let scheduleCursorKey = "scheduleCursor"

    /// The cursor that resumes after the event.
    let cursor: String

    /// The ids of the event.
    let ids: ChangedIDs

    /// Reads the event of a response.
    ///
    /// - Parameters:
    ///   - text: The JSON text of the response.
    ///   - key: The response key of the subscription field.
    /// - Throws: A failed requirement when the response has no event with a
    ///   cursor and a time.
    init(response text: String, at key: String) throws {
        let event = try GraphQLReply(text).object(key)
        cursor = try #require(event["cursor"] as? String)
        _ = try #require(event["at"] as? String)
        ids = ChangedIDs(
            added: event["added"] as? [String] ?? [], changed: event["changed"] as? [String] ?? [],
            removed: event["removed"] as? [String] ?? [])
    }

    /// Queries a root cursor of an endpoint.
    ///
    /// - Parameters:
    ///   - endpoint: The endpoint.
    ///   - field: The field of the cursor.
    /// - Returns: The cursor of the newest change.
    /// - Throws: The fault of the endpoint, or a failed requirement when the
    ///   response has no cursor.
    static func cursor(of endpoint: any GraphQLEndpoint, field: String = cursorKey) async throws -> String {
        let reply = try GraphQLReply(
            await endpoint.execute(query: "{ \(field) }", variables: [:], operationName: nil, viewer: nil))
        return try #require(reply.data?[field] as? String, "no cursor in \(reply.text)")
    }

    /// Gives the first event after a cursor.
    ///
    /// The subscription replays the buffered changes after the cursor at
    /// once. The read also ends when the stream ends, and the test then
    /// fails (test rule T1).
    ///
    /// - Parameters:
    ///   - start: The cursor to resume after.
    ///   - endpoint: The endpoint.
    ///   - field: The field of the subscription.
    /// - Returns: The first event after the cursor.
    /// - Throws: The fault of the endpoint, or a failed requirement when the
    ///   stream ends with no event.
    static func first(
        after start: String, of endpoint: any GraphQLEndpoint, field: String = changesKey
    ) async throws -> ChangeEvent {
        var responses = try await subscription(after: start, of: endpoint, field: field)
        return try ChangeEvent(response: try #require(try await responses.next()), at: field)
    }

    /// Gives each event after `start`, through the event whose cursor is `end`.
    ///
    /// The test reads `end` from the endpoint before the call, thus each event through `end` is
    /// in the buffer of the change log when the subscription starts. The log gives the buffered
    /// events to the stream in the same step that opens the subscription, thus the read takes
    /// them from the stream at once and does not wait for a live change.
    ///
    /// - Parameters:
    ///   - start: The cursor to resume after.
    ///   - end: The cursor of the last event to read, which the endpoint gave before the call.
    ///   - endpoint: The endpoint.
    ///   - field: The field of the subscription.
    /// - Returns: The events after `start` through `end`, oldest first. Empty when `end` is
    ///   `start`.
    /// - Throws: The fault of the endpoint, or a failed requirement when the stream ends before
    ///   the event of `end`.
    static func events(
        after start: String, through end: String, of endpoint: any GraphQLEndpoint, field: String = changesKey
    ) async throws -> [ChangeEvent] {
        var responses = try await subscription(after: start, of: endpoint, field: field)
        var events: [ChangeEvent] = []
        while (events.last?.cursor ?? start) != end {
            events.append(try ChangeEvent(response: try #require(try await responses.next()), at: field))
        }
        return events
    }

    /// Opens the subscription of `field` after a cursor.
    ///
    /// - Parameters:
    ///   - start: The cursor to resume after.
    ///   - endpoint: The endpoint.
    ///   - field: The field of the subscription.
    /// - Returns: The iterator of the responses.
    /// - Throws: The fault of the endpoint.
    private static func subscription(
        after start: String, of endpoint: any GraphQLEndpoint, field: String
    ) async throws -> AsyncThrowingStream<String, Error>.AsyncIterator {
        try await endpoint.subscribe(
            query: "subscription { \(field)(after: \"\(start)\") { \(eventFields) } }", variables: [:],
            operationName: nil, viewer: nil
        ).makeAsyncIterator()
    }
}
