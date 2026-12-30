const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');
const { DatabaseSync } = require('node:sqlite');
const { findNewPrompts, readCopilotHistory } = require('./capture');

const entry = (hash, prompt = hash) => ({ hash, prompt });

test('finds prompts appended to the history', () => {
  const added = findNewPrompts(['a', 'b'], [entry('a'), entry('b'), entry('c')]);
  assert.deepEqual(added, [entry('c')]);
});

test('finds prompts prepended to the history', () => {
  const added = findNewPrompts(['a', 'b'], [entry('c'), entry('a'), entry('b')]);
  assert.deepEqual(added, [entry('c')]);
});

test('finds new prompts as the bounded history rolls over', () => {
  const added = findNewPrompts(['a', 'b', 'c'], [entry('b'), entry('c'), entry('d')]);
  assert.deepEqual(added, [entry('d')]);
});

test('preserves repeated prompts as separate history entries', () => {
  const added = findNewPrompts(['a'], [entry('a'), entry('a')]);
  assert.deepEqual(added, [entry('a')]);
});

test('reads prompt text from a VS Code workspace state database', (t) => {
  const temporaryDirectory = fs.mkdtempSync(path.join(os.tmpdir(), 'copilot-prompt-recorder-'));
  const databasePath = path.join(temporaryDirectory, 'state.vscdb');
  const database = new DatabaseSync(databasePath);
  database.exec('CREATE TABLE ItemTable (key TEXT PRIMARY KEY, value TEXT)');
  database
    .prepare('INSERT INTO ItemTable (key, value) VALUES (?, ?)')
    .run(
      'memento/interactive-session',
      JSON.stringify({
        history: {
          copilot: [{ inputText: 'Keep this prompt', attachments: [] }, { inputText: '' }],
        },
      }),
    );
  database.close();

  t.after(() => fs.rmSync(temporaryDirectory, { recursive: true, force: true }));

  const history = readCopilotHistory(databasePath);
  assert.equal(history.length, 1);
  assert.equal(history[0].prompt, 'Keep this prompt');
  assert.match(history[0].hash, /^[a-f0-9]{64}$/);
});
