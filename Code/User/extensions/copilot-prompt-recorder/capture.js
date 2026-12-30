const { createHash } = require('node:crypto');
const { DatabaseSync } = require('node:sqlite');

const HISTORY_KEY = 'memento/interactive-session';

function readCopilotHistory(databasePath) {
  const database = new DatabaseSync(databasePath, { readOnly: true });

  try {
    const row = database
      .prepare('SELECT value FROM ItemTable WHERE key = ?')
      .get(HISTORY_KEY);

    if (!row) {
      return [];
    }

    if (typeof row.value !== 'string') {
      throw new TypeError('Copilot history state is not stored as text.');
    }

    const state = JSON.parse(row.value);
    const history = state?.history?.copilot;

    if (!Array.isArray(history)) {
      throw new TypeError('Copilot history has an unexpected format.');
    }

    return history
      .filter((entry) => typeof entry?.inputText === 'string' && entry.inputText.trim())
      .map((entry) => ({
        hash: createHash('sha256').update(JSON.stringify(entry)).digest('hex'),
        prompt: entry.inputText,
      }));
  } finally {
    database.close();
  }
}

function findNewPrompts(previousHashes, currentEntries) {
  const rows = Array.from(
    { length: previousHashes.length + 1 },
    () => new Uint16Array(currentEntries.length + 1),
  );

  for (let previousIndex = previousHashes.length - 1; previousIndex >= 0; previousIndex -= 1) {
    for (let currentIndex = currentEntries.length - 1; currentIndex >= 0; currentIndex -= 1) {
      rows[previousIndex][currentIndex] =
        previousHashes[previousIndex] === currentEntries[currentIndex].hash
          ? rows[previousIndex + 1][currentIndex + 1] + 1
          : Math.max(rows[previousIndex + 1][currentIndex], rows[previousIndex][currentIndex + 1]);
    }
  }

  const newPrompts = [];
  let previousIndex = 0;
  let currentIndex = 0;

  while (currentIndex < currentEntries.length) {
    if (
      previousIndex < previousHashes.length &&
      previousHashes[previousIndex] === currentEntries[currentIndex].hash
    ) {
      previousIndex += 1;
      currentIndex += 1;
    } else if (
      previousIndex < previousHashes.length &&
      rows[previousIndex + 1][currentIndex] >= rows[previousIndex][currentIndex + 1]
    ) {
      previousIndex += 1;
    } else {
      newPrompts.push(currentEntries[currentIndex]);
      currentIndex += 1;
    }
  }

  return newPrompts;
}

module.exports = {
  findNewPrompts,
  readCopilotHistory,
};
