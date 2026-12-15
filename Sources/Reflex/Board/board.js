function createBoard() {
  const board = crypto.randomUUID();
  const lanes = ["Inbox", "Review", "Done"];
  const tickets = [
    [42, "Tune microphone levels", "Inbox", "Audio"],
    [16, "Restore last session", "Inbox", "Runtime"],
    [71, "Sync keyboard shortcuts", "Review", "Desktop"],
    [29, "Polish empty states", "Review", "Design"],
    [38, "Add focus indicators", "Done", "Design"],
    [54, "Export activity log", "Done", "Runtime"],
  ].map(([id, title, lane, tag]) => ({id, title, lane, tag, version: 1}));
  const ledger = new Map();
  let highlights = [];
  let selected = [];
  function select(ids) {
    selected = ids;
    if (typeof document === "undefined") return;
    for (const card of document.querySelectorAll(".ticket")) {
      card.setAttribute("aria-pressed", String(ids.includes(Number(card.dataset.id))));
    }
  }
  function read(id) {
    const ticket = tickets.find(t => t.id === id);
    return {board, ticket: ticket ? {...ticket} : null};
  }
  function commit(move, source = "Reflex") {
    return commitAll([move], source);
  }

  // Check the complete set in the same JS turn as the writes.
  function commitAll(moves, source = "Reflex") {
    if (!Array.isArray(moves) || !moves.length || moves.length > 3) return false;
    const operations = moves.map(m => m.operation);
    if (new Set(operations).size !== moves.length ||
        new Set(moves.map(m => m.ticket.id)).size !== moves.length) return false;
    const batch = JSON.stringify(moves.map(({board, operation, ticket, destination}) =>
      [board, operation, ticket.id, ticket.version, ticket.title, ticket.lane, destination]));
    if (operations.some(op => ledger.has(op))) {
      return operations.every(op => ledger.get(op)?.batch === batch);
    }
    const rows = moves.map(m => tickets.find(t => t.id === m.ticket.id));
    for (const [index, move] of moves.entries()) {
      const current = rows[index];
      const {ticket, destination} = move;
      if (move.board !== board || !move.operation || !current ||
          !lanes.includes(destination) || current.version !== ticket.version ||
          current.lane !== ticket.lane || current.lane === destination ||
          current.title !== ticket.title) return false;
    }
    moves.forEach(({operation, destination, ticket}, index) => {
      const current = rows[index];
      current.lane = destination;
      current.version++;
      ledger.set(operation, {source, batch, id: current.id, from: ticket.lane,
        to: destination, version: current.version});
    });
    if (highlights.some(h => rows.some(t => t.id === h.id))) highlights = [];
    render();
    return true;
  }
  function verify(move) {
    const receipt = ledger.get(move.operation);
    const {ticket} = read(move.ticket.id);
    return move.board === board && receipt?.id === ticket?.id &&
      receipt.version === ticket.version && receipt.to === move.destination ? ticket : null;
  }
  function render() {
    if (typeof document === "undefined") return;
    const el = (tag, text, cls) => {
      const item = document.createElement(tag);
      item.textContent = text;
      if (cls) item.className = cls;
      return item;
    };
    const grid = document.querySelector("main");
    grid.replaceChildren();
    for (const lane of lanes) {
      const col = el("section", "", lane);
      const cards = tickets.filter(t => t.lane === lane);
      const head = el("h2", lane);
      head.append(el("small", cards.length));
      col.append(head);
      for (const highlight of highlights.filter(h => h.to === lane)) {
        const ticket = tickets.find(t => t.id === highlight.id);
        if (ticket) {
          const preview = el("div", "", "ghost");
          preview.append(el("small", "Preview from " + ticket.lane),
            el("strong", "#" + ticket.id + " · " + ticket.title));
          col.append(preview);
        }
      }
      for (const t of cards) {
        const highlight = highlights.find(h => h.id === t.id);
        const card = el("button", "", highlight ? "ticket active" : "ticket");
        card.dataset.id = t.id;
        card.setAttribute("aria-pressed", String(selected.includes(t.id)));
        card.disabled = highlights.length > 0;
        card.onclick = () => window.webkit?.messageHandlers?.selectTicket?.postMessage(JSON.stringify(read(t.id)));
        card.append(el("small", "#" + t.id), el("strong", t.title), el("span", t.tag));
        if (highlight?.id === t.id) card.append(el("b", "Proposed: " + highlight.to));
        col.append(card);
      }
      grid.append(col);
    }
    const history = document.querySelector("ol");
    history.replaceChildren(...Array.from(ledger.values()).reverse().map(r =>
      el("li", r.source + "   ·   #" + r.id + "   " + r.from + " → " + r.to + "   ·   v" + r.version)));
    document.querySelector("output").textContent = ledger.size + (ledger.size === 1 ? " write" : " writes");
  }
  function preview(items) { selected = []; highlights = items; render(); }
  function reorder() { tickets.reverse(); render(); }
  function simulateEdit() {
    const {ticket} = read(42);
    const changed = commit({ticket, board, operation: crypto.randomUUID(),
      destination: ticket.lane === "Review" ? "Inbox" : "Review"}, "External edit");
    if (changed && typeof window !== "undefined") {
      window.webkit?.messageHandlers?.externalEdit?.postMessage(JSON.stringify(read(ticket.id)));
    }
  }
  render();
  return {read, commit, commitAll, verify, preview, select, reorder, simulateEdit};
}
if (typeof module !== "undefined") module.exports = createBoard;
else {
  window.board = createBoard();
  document.querySelector("#reorder").onclick = board.reorder;
  const historyToggle = document.querySelector("#history");
  historyToggle.onclick = () => {
    const log = document.querySelector("ol");
    log.hidden = !log.hidden;
    historyToggle.setAttribute("aria-expanded", String(!log.hidden));
  };
  document.querySelector("#edit").onclick = board.simulateEdit;
}
