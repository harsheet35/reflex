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
    let input = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
    let words = input.split(whereSeparator: { $0.isWhitespace || $0 == "," }).map(String.init)
    guard let last = words.last,
      let lane = Lane.allCases.first(where: { $0.rawValue.lowercased() == last })
    else { return nil }
    if words.count == 2, words.first == "actually", let previous {
      return Intent(id: previous, destination: lane)
    }
    guard words.count == 4, words[0] == "move", words[2] == "to",
      let id = Int(words[1].hasPrefix("#") ? String(words[1].dropFirst()) : words[1]),
      id > 0, id <= 999999
    else { return nil }
    return Intent(id: id, destination: lane)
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

// Serial ownership belongs to the UI actor. A stale callback must never consume a newer approval.
public struct Session: Sendable {
  public private(set) var revision = UUID()
  public private(set) var pending: Move?
  public private(set) var inFlight: Move?
  public private(set) var undo: Move?

  public init() {}

  public mutating func invalidate() {
    revision = UUID()
    pending = nil
  }

  public mutating func observeEdit(board: String, ticket: Ticket) {
    if let undo, undo.board == board, undo.ticket.id == ticket.id,
      undo.ticket.version < ticket.version
    {
      self.undo = nil
    }
    if let pending, pending.board == board, pending.ticket.id == ticket.id,
      pending.ticket.version < ticket.version
    {
      invalidate()
    }
  }

  public mutating func propose(_ move: Move, for request: UUID) -> Bool {
    guard revision == request, inFlight == nil, pending == nil,
      move.ticket.lane != move.destination
    else { return false }
    pending = move
    return true
  }

  public mutating func dispatch(_ approved: Move) -> Bool {
    guard approved == pending, inFlight == nil else { return false }
    invalidate()
    inFlight = approved
    return true
  }

  public mutating func finish(_ move: Move, observed: Ticket?) -> Bool {
    guard inFlight == move else { return false }
    inFlight = nil
    undo = nil
    guard observed == move.expected else { return false }
    undo = Move(board: move.board, ticket: move.expected, destination: move.ticket.lane)
    return true
  }
}
