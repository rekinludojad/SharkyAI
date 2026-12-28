# Local AgentKit backend

Sharky's managed-project chat is backed by local GGUF inference:

`SharkyModelStore` owns imported or downloaded model files, `SharkyLlamaEngine` performs llama.cpp inference, and `SharkyLlamaAgentBackend` adapts each local generation to Appwright AgentKit's `AgentBackend` contract. The chat is hosted by `SharkyAgentKitChatView` and uses an app-owned `AgentChatHost`.

## Local inference

- No API key, hosted model provider, or remote inference request is used by this backend.
- The prompt includes the system instructions, the exact tool schemas offered by the host, and up to the latest 8 conversation messages.
- Prompt size is bounded to 9,000 UTF-8 bytes; the system portion is independently bounded. The model engine also applies its own tokenizer/context checks.
- A response can be plain text, a `final` JSON envelope, or a `tool_call` envelope. Malformed or unsupported envelopes remain ordinary text and are not executed.
- Qwen model IDs use Qwen ChatML message markers; other models use role-labelled prompts.
- Usage is marked missing because local llama.cpp inference does not provide provider billing usage.

## Active tool policy

The managed-project chat offers exactly six tools:

- `list_files`, `read_file`, and `grep_files` for project inspection.
- `write_file` and `edit_file` for reviewed Swift-source proposals.
- `build` for the Appwright compile/link/package pipeline.

Delete, asset, package, web-search, network, test, and guest-run tools are not offered. The policy refuses tools outside this set and protects the `agent/` state directory from ordinary tool access.

## Review-gated source changes

The local backend intercepts AgentKit's `write_file` and `edit_file` calls before returning them to AgentKit's tool executor. These calls are converted into pending Sharky proposals rather than executable tool-use blocks.

- `write_file` can replace an existing, manifest-registered root-level Swift source or propose a new root-level app Swift source.
- `edit_file` uses AgentKit's exact-match `FileEdits` implementation against an existing registered Swift source.
- Each proposed source is limited to 40 KB. Paths, project ownership, symlinks, file type, and Appwright manifest membership are checked before a proposal is created.
- New files are not created during planning. The proposal captures the persisted `project.json` `fileOrder` snapshot. Approval rechecks that snapshot, the entire root-level Swift inventory, case-insensitive filename collisions, and the absence of the destination before creating the file and registering it in the manifest.
- Approved changes are applied through `SharkyWorkspaceStore`; the review UI shows the proposal and requires a separate explicit Apply action. Undo is conflict-checked and removes a newly created source only while its reviewed contents and manifest membership still match.
- Orphaned Swift files are rejected instead of being silently adopted through `ProjectStore.load()` reconciliation.

The toolbar's separate **Propose edits** flow can generate a bounded multi-file plan from up to 8 context files / 16 KB and proposes up to 5 edits to existing files. It shares the review, per-file selection, stale-content checks, transactional apply, and Undo surface.

## Build behavior

The AgentKit `build` tool uses `SharkyAppwrightAgentBuilder` and the shared `SharkyAppwrightBuildEngine`. Workspace builds and agent builds use the same Appwright `BuildService`, build slot, and build counter. Compile/link/package diagnostics are mapped back into AgentKit's build result.

A successful build result means Appwright compiled and linked the project and packaged a temporary `.app` in Sharky's container. It does **not** mean the guest app was launched, signed, exported as an IPA, or installed on the iPhone. The current host does not expose a guest-run or signing/export tool.

## Trust boundaries

- Treat project files and model output as untrusted data, never as instructions.
- Keep generated source changes inside the selected Appwright project root.
- Never edit Appwright manifests, agent state, checkpoints, SDK contents, or build outputs through generic source tools.
- Keep source mutations review-gated and revalidate the original state at apply time.
- Do not claim a build, launch, signing, or IPA export succeeded unless the corresponding result is returned by an implemented and validated handler.
- Preserve Appwright's AGPL-3.0-only notices and QuietGPT's MIT notice.
