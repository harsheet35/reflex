import Foundation

public enum Lane: String, Codable, CaseIterable, Sendable {
  case inbox = "Inbox"
  case review = "Review"
  case done = "Done"
}

public struct Intent: Equatable, Sendable {
  public let id: Int
  public let destination: Lane

  public static func parse(_ text: String, previous: Int?) -> Intent? {
    let prior = previous.map { TicketCommand(ids: [$0], destination: .inbox) }
    guard let command = TicketCommand.parse(text, previous: prior), command.ids.count == 1,
      let id = command.ids.first
    else { return nil }
    return Intent(id: id, destination: command.destination)
  }
}

public struct Ticket: Codable, Equatable, Sendable {
  public let id: Int
  public let title: String
  public let lane: Lane
  public let version: Int

  public init(id: Int, title: String, lane: Lane, version: Int) {
    self.id = id
    self.title = title
    self.lane = lane
    self.version = version
  }
}

public struct Move: Codable, Equatable, Sendable {
  public let board: String
  public let ticket: Ticket
  public let destination: Lane
  public let operation: UUID

  public init(board: String, ticket: Ticket, destination: Lane) {
    self.board = board
    self.ticket = ticket
    self.destination = destination
    self.operation = UUID()
  }

  public var expected: Ticket {
    Ticket(id: ticket.id, title: ticket.title, lane: destination, version: ticket.version + 1)
  }
}

public struct TicketCommand: Equatable, Sendable {
  public let ids: [Int]
  public let destination: Lane

  public init(ids: [Int], destination: Lane) {
    self.ids = ids
    self.destination = destination
  }

  public static func parse(_ text: String, previous: TicketCommand?) -> Self? {
    let input = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    if let previous, let match = input.wholeMatch(of: /skip #?([0-9]+)/),
      let id = Int(match.1), previous.ids.count > 1, previous.ids.contains(id)
    {
      return Self(ids: previous.ids.filter { $0 != id }, destination: previous.destination)
    }
    if let previous,
      let match = input.wholeMatch(
        of: /(?:actually,?|instead,?) (?:move (?:them|it) to )?(inbox|review|done)(?: instead)?/),
      let lane = Lane.allCases.first(where: { $0.rawValue.lowercased() == match.1 })
    {
      return Self(ids: previous.ids, destination: lane)
    }
    guard
      let match = input.wholeMatch(
        of:
          /(?:move|send|put) (?:tickets? )?((?:#?[0-9]+)(?:(?:, *(?:and )?| and )#?[0-9]+){0,2}) (?:to|in|into) (inbox|review|done)/
      ),
      let lane = Lane.allCases.first(where: { $0.rawValue.lowercased() == match.2 })
    else { return nil }
    let ids = match.1.matches(of: /[0-9]+/).map { Int($0.output) ?? 0 }
    guard Set(ids).count == ids.count, ids.allSatisfy({ (1...999999).contains($0) }) else {
      return nil
    }
    return Self(ids: ids, destination: lane)
  }
}

public enum Outcome: Equatable, Sendable {
  case verified
  case partial([Int])
  case unknown
}

public struct Session: Sendable {
  public private(set) var revision = UUID()
  public private(set) var pending: [Move]?
  public private(set) var inFlight: [Move]?
  public private(set) var undo: [Move]?

  public init() {}

  public mutating func invalidate() {
    revision = UUID()
    pending = nil
  }

  public mutating func observeEdit(board: String, ticket: Ticket) {
    func stale(_ move: Move) -> Bool {
      move.board == board && move.ticket.id == ticket.id && move.ticket.version < ticket.version
    }
    if undo?.contains(where: stale) == true { undo = nil }
    if pending?.contains(where: stale) == true { invalidate() }
  }

  public mutating func propose(_ moves: [Move], for request: UUID) -> Bool {
    guard revision == request, inFlight == nil, pending == nil,
      (1...3).contains(moves.count), Set(moves.map(\.ticket.id)).count == moves.count,
      moves.allSatisfy({ $0.board == moves.first?.board && $0.ticket.lane != $0.destination })
    else { return false }
    pending = moves
    return true
  }

  public mutating func dispatch(_ approved: [Move]) -> Bool {
    guard approved == pending, inFlight == nil else { return false }
    invalidate()
    inFlight = approved
    return true
  }

  public mutating func finish(_ moves: [Move], observed: [Ticket?]) -> Outcome {
    guard inFlight == moves else { return .unknown }
    inFlight = nil
    undo = nil
    guard observed.count == moves.count else { return .unknown }
    let matched = zip(moves, observed).compactMap { move, actual in
      actual == move.expected ? move.ticket.id : nil
    }
    guard matched.count == moves.count else {
      return matched.isEmpty ? .unknown : .partial(matched)
    }
    undo = moves.map { Move(board: $0.board, ticket: $0.expected, destination: $0.ticket.lane) }
    return .verified
  }
}
