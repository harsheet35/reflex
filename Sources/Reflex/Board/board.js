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
  let highlight = null;
  function read(id) {
    const ticket = tickets.find(t => t.id === id);
    return {board, ticket: ticket ? {...ticket} : null};
  }
  function commit(move, source = "Reflex") {
    const {operation, destination, ticket} = move;
    const current = tickets.find(t => t.id === ticket.id);
    if (move.board !== board || !operation || !current) return false;
    const prior = ledger.get(operation);
    if (prior) return prior.id === current.id && prior.to === destination &&
      prior.version === ticket.version + 1 && prior.from === ticket.lane;
    if (!lanes.includes(destination) || current.version !== ticket.version ||
        current.lane !== ticket.lane || current.lane === destination ||
        current.title !== ticket.title) return false;
    // Validation, write and receipt share one synchronous turn.
    current.lane = destination;
    current.version++;
    ledger.set(operation, {source, id: current.id, from: ticket.lane, to: destination, version: current.version});
    if (highlight?.id === current.id) highlight = null;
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
      if (highlight?.to === lane) {
        const ticket = tickets.find(t => t.id === highlight.id);
        if (ticket) {
          const preview = el("div", "", "ghost");
          preview.append(el("small", "Preview from " + ticket.lane),
            el("strong", "#" + ticket.id + " · " + ticket.title));
          col.append(preview);
        }
      }
      for (const t of cards) {
        const card = el("article", "", highlight?.id === t.id ? "active" : "");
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
  function preview(id, to) { highlight = id ? {id, to} : null; render(); }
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
  return {read, commit, verify, preview, reorder, simulateEdit};
}
if (typeof module !== "undefined") module.exports = createBoard;
else {
  window.board = createBoard();
  document.querySelector("#reorder").onclick = board.reorder;
  document.querySelector("#edit").onclick = board.simulateEdit;
}
