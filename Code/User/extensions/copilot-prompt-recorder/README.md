# Local Copilot Prompt Recorder

This local VS Code extension watches the current workspace's VS Code state database for new GitHub Copilot chat input-history entries. It appends only the submitted prompt text and timestamp to `.ai/prompts.jsonl` in that workspace.

The extension reads local VS Code state; it does not send prompts anywhere. It does not record Copilot responses or backfill prompts that existed when the extension first starts. It adds `.ai/prompts.jsonl` to the workspace `.gitignore` before writing, to avoid accidentally committing prompt contents.

## Limitations

VS Code does not currently expose a stable public API for passively observing messages sent to its built-in Copilot Chat participant. This extension therefore reads the local `memento/interactive-session` history entry from VS Code's SQLite workspace state database. That is an internal format and may change in a future VS Code release. If the format changes or the history database cannot be read, the extension reports the error in the **Copilot Prompt Recorder** Output channel and retries.

The watcher polls every 1.5 seconds and tracks the recent prompt-history list. As a result, it records new Copilot chat prompts only while the matching workspace database is available. It does not capture inline completions.

## Controls

- `copilotPromptRecorder.enabled`: enable or disable prompt capture (default: `true`).
- **Copilot Prompt Recorder: Show Output**: open diagnostic output.
