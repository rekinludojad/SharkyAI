# Local AgentKit backend

Sharky's local model path is designed to keep inference on the iPhone:

`SharkyModelStore` owns imported/downloaded GGUF files, `SharkyLlamaEngine` performs llama.cpp inference, and `SharkyLlamaAgentBackend` adapts one model turn to Appwright AgentKit's `AgentBackend` contract.

## Current implementation

- No API key or remote inference request is used by the local backend.
- The backend passes the system prompt, the latest 12 conversation messages and the exact offered tool schemas to the local model.
- A model can return plain text, a `final` JSON envelope, or a `tool_call` envelope.
- Tool calls are returned as AgentKit `AgentTurn` tool-use blocks. AgentKit remains responsible for validating and executing them.
- Malformed tool-call envelopes are treated as ordinary text and are not executed.
- Qwen model IDs use the Qwen ChatML message markers; other models use a plain role-labelled prompt.
- Usage is marked missing because llama.cpp does not provide provider token billing data.

## Important boundaries

This adapter is a backend implementation, not yet the complete app integration. The current workspace still uses Sharky's existing local proposal/planning flows. The next integration step is to construct an `AgentChat` for an Appwright-managed `ProjectStore`, provide an app-owned `AgentBuilding` implementation, set a restrictive `ToolPolicy`, and host `AgentChatView` with a Sharky `AgentChatHost`.

Until that host and builder exist, the backend must not be presented as the active workspace chat. Build, run, test, signing and IPA export must remain unavailable unless the corresponding on-device handlers are actually installed and validated.

## Safety defaults for the eventual host

- Do not offer `build`, `run`, or `test` until the on-device toolchain and handlers are available.
- Do not offer web, package download, or network access by default.
- Keep generated project edits inside the Appwright-managed project root.
- Keep `agent/`, manifests, snapshots and checkpoints out of generic source editing.
- Require explicit user approval before applying broad or destructive changes.
- Preserve Appwright's AGPL-3.0-only notices and QuietGPT's MIT notice.
