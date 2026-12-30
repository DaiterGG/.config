const assert = require('node:assert/strict');
const fs = require('node:fs');
const os = require('node:os');
const path = require('node:path');
const test = require('node:test');
const { writePrompt } = require('./storage');

function createWorkspace(t) {
  const workspace = fs.mkdtempSync(path.join(os.tmpdir(), 'copilot-prompt-workspace-'));
  t.after(() => fs.rmSync(workspace, { recursive: true, force: true }));
  return workspace;
}

test('writes prompt JSONL and adds it to gitignore', (t) => {
  const workspace = createWorkspace(t);
  fs.writeFileSync(path.join(workspace, '.gitignore'), 'target/');

  const logPath = writePrompt(workspace, 'Keep this prompt local');
  const records = fs.readFileSync(logPath, 'utf8').trim().split('\n').map(JSON.parse);

  assert.equal(records.length, 1);
  assert.equal(records[0].prompt, 'Keep this prompt local');
  assert.match(records[0].timestamp, /^\d{4}-\d\d-\d\dT/);
  assert.equal(fs.readFileSync(path.join(workspace, '.gitignore'), 'utf8'), 'target/\n.ai/prompts.jsonl\n');
});

test('does not duplicate an existing ignore rule', (t) => {
  const workspace = createWorkspace(t);
  fs.writeFileSync(path.join(workspace, '.gitignore'), '.ai/prompts.jsonl\n');

  writePrompt(workspace, 'Another prompt');

  assert.equal(fs.readFileSync(path.join(workspace, '.gitignore'), 'utf8'), '.ai/prompts.jsonl\n');
});

test('refuses to write through a log symlink', (t) => {
  const workspace = createWorkspace(t);
  const outsidePath = path.join(workspace, 'outside.txt');
  const logDirectory = path.join(workspace, '.ai');
  fs.mkdirSync(logDirectory);
  fs.writeFileSync(outsidePath, '');
  fs.symlinkSync(outsidePath, path.join(logDirectory, 'prompts.jsonl'));

  assert.throws(() => writePrompt(workspace, 'Do not write through links'), /symbolic-link prompt log/);
  assert.equal(fs.readFileSync(outsidePath, 'utf8'), '');
});
