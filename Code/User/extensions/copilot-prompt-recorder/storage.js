const fs = require('node:fs');
const path = require('node:path');

const LOG_RELATIVE_PATH = '.ai/prompts.jsonl';

function ensureGitIgnored(workspaceRoot) {
  const gitignorePath = path.join(workspaceRoot, '.gitignore');

  if (fs.existsSync(gitignorePath) && fs.lstatSync(gitignorePath).isSymbolicLink()) {
    throw new Error('Refusing to edit a symbolic-link .gitignore.');
  }

  const currentContents = fs.existsSync(gitignorePath)
    ? fs.readFileSync(gitignorePath, 'utf8')
    : '';
  const ignoredPatterns = new Set(currentContents.split(/\r?\n/).map((line) => line.trim()));

  if (
    ignoredPatterns.has('.ai/') ||
    ignoredPatterns.has('/.ai/') ||
    ignoredPatterns.has(LOG_RELATIVE_PATH) ||
    ignoredPatterns.has(`/${LOG_RELATIVE_PATH}`)
  ) {
    return;
  }

  const separator = currentContents && !currentContents.endsWith('\n') ? '\n' : '';
  fs.appendFileSync(gitignorePath, `${separator}${LOG_RELATIVE_PATH}\n`, {
    encoding: 'utf8',
    mode: 0o644,
  });
}

function writePrompt(workspaceRoot, prompt) {
  const rootPath = fs.realpathSync(workspaceRoot);
  const logDirectory = path.join(rootPath, '.ai');
  fs.mkdirSync(logDirectory, { recursive: true, mode: 0o700 });

  const realLogDirectory = fs.realpathSync(logDirectory);
  const relativeDirectory = path.relative(rootPath, realLogDirectory);

  if (relativeDirectory.startsWith('..') || path.isAbsolute(relativeDirectory)) {
    throw new Error('The .ai directory resolves outside the current workspace.');
  }

  ensureGitIgnored(rootPath);

  const logPath = path.join(realLogDirectory, 'prompts.jsonl');
  if (fs.existsSync(logPath) && fs.lstatSync(logPath).isSymbolicLink()) {
    throw new Error('Refusing to write through a symbolic-link prompt log.');
  }

  const record = JSON.stringify({
    timestamp: new Date().toISOString(),
    prompt,
  });

  fs.appendFileSync(logPath, `${record}\n`, { encoding: 'utf8', mode: 0o600 });
  fs.chmodSync(logPath, 0o600);
  return logPath;
}

module.exports = {
  writePrompt,
};
