const fs = require('node:fs');
const path = require('node:path');
const vscode = require('vscode');
const { findNewPrompts, readCopilotHistory } = require('./capture');
const { writePrompt } = require('./storage');

const POLL_INTERVAL_MS = 1500;
const LOG_RELATIVE_PATH = '.ai/prompts.jsonl';
const SNAPSHOT_STATE_PREFIX = 'historySnapshot:';

function normalizePath(filePath) {
  const resolvedPath = path.resolve(filePath);
  return process.platform === 'win32' ? resolvedPath.toLowerCase() : resolvedPath;
}

function uriToFsPath(uriString) {
  try {
    const uri = vscode.Uri.parse(uriString);
    return uri.scheme === 'file' ? uri.fsPath : undefined;
  } catch {
    return undefined;
  }
}

function findWorkspaceDatabase(userDataPath, folders, workspaceFile) {
  const workspaceStoragePath = path.join(userDataPath, 'workspaceStorage');

  if (!fs.existsSync(workspaceStoragePath)) {
    return [];
  }

  const matchingFolders = new Map(
    folders.map((folder) => [normalizePath(folder.uri.fsPath), folder.uri.fsPath]),
  );
  const workspaceFilePath = workspaceFile ? normalizePath(workspaceFile.fsPath) : undefined;
  const matches = [];

  for (const entry of fs.readdirSync(workspaceStoragePath, { withFileTypes: true })) {
    if (!entry.isDirectory()) {
      continue;
    }

    const entryPath = path.join(workspaceStoragePath, entry.name);
    const workspaceJsonPath = path.join(entryPath, 'workspace.json');

    if (!fs.existsSync(workspaceJsonPath)) {
      continue;
    }

    try {
      const metadata = JSON.parse(fs.readFileSync(workspaceJsonPath, 'utf8'));
      const folderPath = metadata.folder ? uriToFsPath(metadata.folder) : undefined;
      const storedWorkspacePath = metadata.workspace ? uriToFsPath(metadata.workspace) : undefined;
      const matchedFolder = folderPath ? matchingFolders.get(normalizePath(folderPath)) : undefined;
      const isWorkspaceMatch =
        workspaceFilePath &&
        storedWorkspacePath &&
        normalizePath(storedWorkspacePath) === workspaceFilePath;

      if (!matchedFolder && !isWorkspaceMatch) {
        continue;
      }

      const databasePath = path.join(entryPath, 'state.vscdb');

      if (fs.existsSync(databasePath)) {
        const walPath = `${databasePath}-wal`;
        const walModifiedAt = fs.existsSync(walPath) ? fs.statSync(walPath).mtimeMs : 0;
        matches.push({
          id: entry.name,
          databasePath,
          workspaceRoot: matchedFolder || folders[0].uri.fsPath,
          modifiedAt: Math.max(fs.statSync(databasePath).mtimeMs, walModifiedAt),
        });
      }
    } catch (error) {
      if (error.code !== 'ENOENT' && error.name !== 'SyntaxError') {
        throw error;
      }
    }
  }

  return matches.sort((left, right) => right.modifiedAt - left.modifiedAt).slice(0, 1);
}

function activate(context) {
  const output = vscode.window.createOutputChannel('Copilot Prompt Recorder');
  context.subscriptions.push(output);

  const userDataPath = path.resolve(context.globalStorageUri.fsPath, '..', '..');
  const reportedErrors = new Set();
  let isPolling = false;
  let reportedReady = false;

  function reportError(error) {
    const message = error instanceof Error ? error.message : String(error);

    if (!reportedErrors.has(message)) {
      reportedErrors.add(message);
      output.appendLine(`[error] ${message}`);
    }
  }

  async function poll() {
    if (isPolling || !vscode.workspace.getConfiguration('copilotPromptRecorder').get('enabled', true)) {
      return;
    }

    isPolling = true;

    try {
      const folders = vscode.workspace.workspaceFolders || [];

      if (!folders.length) {
        return;
      }

      const matches = findWorkspaceDatabase(
        userDataPath,
        folders,
        vscode.workspace.workspaceFile,
      );

      if (!matches.length) {
        if (!reportedErrors.has('workspace-database-not-found')) {
          reportedErrors.add('workspace-database-not-found');
          output.appendLine('Waiting for this workspace to create its Copilot history database.');
        }
        return;
      }

      const { id, databasePath, workspaceRoot } = matches[0];
      const currentEntries = readCopilotHistory(databasePath);
      const snapshotKey = `${SNAPSHOT_STATE_PREFIX}${id}`;
      const previousHashes = context.globalState.get(snapshotKey);

      if (!Array.isArray(previousHashes)) {
        await context.globalState.update(
          snapshotKey,
          currentEntries.map((entry) => entry.hash),
        );
        output.appendLine(`Watching Copilot prompt history for ${workspaceRoot}.`);
        return;
      }

      const newPrompts = findNewPrompts(previousHashes, currentEntries);

      if (newPrompts.length) {
        const logPaths = new Set();

        for (const entry of newPrompts) {
          logPaths.add(writePrompt(workspaceRoot, entry.prompt));
        }

        output.appendLine(
          `Recorded ${newPrompts.length} new prompt(s) in ${[...logPaths].join(', ')}.`,
        );
      }

      await context.globalState.update(
        snapshotKey,
        currentEntries.map((entry) => entry.hash),
      );

      if (!reportedReady) {
        reportedReady = true;
        vscode.window.showInformationMessage(
          `Copilot prompt capture is active. New prompts go to ${LOG_RELATIVE_PATH} and are ignored by Git.`,
        );
      }
    } catch (error) {
      reportError(error);
    } finally {
      isPolling = false;
    }
  }

  context.subscriptions.push(
    vscode.commands.registerCommand('localCopilotPromptRecorder.showOutput', () => output.show()),
  );

  const timer = setInterval(() => {
    void poll();
  }, POLL_INTERVAL_MS);

  context.subscriptions.push(new vscode.Disposable(() => clearInterval(timer)));
  void poll();
}

function deactivate() {}

module.exports = {
  activate,
  deactivate,
};
