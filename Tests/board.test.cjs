const test = require('node:test');
const assert = require('node:assert/strict');
const createBoard = require('../Sources/Reflex/Board/board.js');
const proposal = b => ({...b.read(42), destination:'Done', operation:crypto.randomUUID()});

test('row reorder preserves identity and retry preserves exactly one write', () => {
  const b = createBoard(), p = proposal(b);
  b.reorder();
  b.commit(p); // Ignore the ACK to exercise recovery through the receipt.
  assert.equal(b.verify(p).lane, 'Done');
  assert.ok(b.commit(p));
  assert.equal(b.read(42).ticket.version, 2);
  assert.equal(b.read(16).ticket.version, 1);
  assert.equal(b.commit({...p,destination:'Review'}),false);
});

test('a new board rejects the old proposal', () => {
  const b = createBoard(), p = proposal(b);
  assert.equal(createBoard().commit(p), false);
});

test('a concurrent edit prevents both stale approval and false verification', () => {
  const b = createBoard(), p = proposal(b);
  b.simulateEdit();
  assert.equal(b.commit(p), false);
  assert.equal(b.verify(p), null);
  assert.equal(b.read(42).ticket.lane,'Review');
});

test('a concurrent edit prevents undo even if the visible lane looks identical again', () => {
  const b = createBoard(), p = proposal(b);
  assert.ok(b.commit(p));
  const undo = {...b.read(42), destination:'Inbox', operation:crypto.randomUUID()};
  b.simulateEdit();
  assert.ok(b.commit(proposal(b)));
  assert.equal(b.commit(undo),false);
  assert.equal(b.verify(p),null);
});

test('a stale second ticket blocks the entire batch before the first write', () => {
  const b = createBoard();
  const second = proposal(b);
  const first = {...b.read(16), destination:'Done', operation:crypto.randomUUID()};
  b.simulateEdit();
  assert.equal(b.commitAll([first, second]), false);
  assert.equal(b.read(16).ticket.version, 1);
  assert.equal(b.verify(first), null);
});

test('one receipt per ticket, exact replay only, full set required', () => {
  const b = createBoard();
  const batch = [42,16,71].map(id => ({...b.read(id), destination:'Done', operation:crypto.randomUUID()}));
  assert.equal(b.commitAll([]), false);
  assert.equal(b.commitAll([...batch, {...b.read(29), destination:'Done', operation:crypto.randomUUID()}]), false);
  assert.equal(b.commitAll([batch[0], {...batch[0], operation:crypto.randomUUID()}]), false);
  assert.equal(b.commitAll([batch[0], {...batch[1], operation:batch[0].operation}]), false);
  b.reorder();
  assert.ok(b.commitAll(batch));
  assert.ok(b.commitAll(batch));
  assert.equal(b.commitAll(batch.slice(1)), false);
  for (const move of batch) assert.equal(b.verify(move).version, 2);
});
