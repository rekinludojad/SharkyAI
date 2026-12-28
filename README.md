# Sharky AI 🦈

**An iPhone-first, local-AI app studio for building real iOS projects.**

Sharky is being designed around an Appwright-style workflow: describe an app, let a coding agent understand a real Swift project, review proposed edits, build for iPhone, and retrieve an IPA after signing is configured.

## Non-negotiable product rules

- **Free to use:** no paid AI APIs, subscriptions, credits, paid inference endpoints, or required paid hosting.
- **Local AI first:** llama.cpp runs compatible GGUF models on the iPhone. Apple Foundation Models is an optional on-device provider.
- **No bundled model weights:** models are downloaded or imported separately and stored on the device.
- **Offline inference:** once a GGUF model is present, prompting and generation happen locally.
- **Review before write:** generated edits are proposals. They are never saved without explicit user action.
- **Honest delivery:** a simulator build, unsigned iPhone app, signed archive, and installable IPA are different things.

## Current implementation

- [x] SwiftUI app shell, navigation, and design tokens.
- [x] Workspace folder picker, security-scoped access, browsing, and text editor.
- [x] Atomic save and unsaved-change protection.
- [x] Path confinement and symlink escape checks in the workspace store.
- [x] Optional Apple Foundation Models adapter with SDK availability fallback.
- [x] llama.cpp runtime dependency through the public llama.swift Swift package.
- [x] GGUF model manager: download, import from Files, select, and remove.
- [x] Starter catalog entry for Qwen2.5-Coder-1.5B-Instruct GGUF (Q4_K_M, Apache 2.0).
- [x] Local single-file coding proposal flow using the selected GGUF model.
- [x] Manual review before applying a proposal to the editor.
- [x] GitHub Actions workflow for an unsigned physical-iPhone build.
- [x] Package the unsigned app as an IPA archive for a separate signing step.
- [ ] Multi-file project context, structured plan, exact diffs, and transactional apply/rollback.
- [ ] GitHub repository sync with explicit commit/push approval.
- [ ] Automated build-log diagnosis and repair loop.
- [ ] User-configured signing and IPA export.
- [ ] Validation on a physical iPhone.

## Architecture

1. **Core app:** SwiftUI interface, workspace, editor, project history, agent approvals, and GitHub sync.
2. **Local AI:** llama.cpp via llama.swift, with optional Apple Foundation Models. Model downloads are separate from the IPA.
3. **Build engine:** GitHub Actions macOS runners compile an unsigned iPhone app. Signing and IPA export are a separate step.

## Local AI documentation

See [docs/LOCAL_AI.md](docs/LOCAL_AI.md) for runtime details, model licensing, storage, and privacy behavior.

## QuietGPT inspiration and attribution

The visual and interaction reference is [pdsdm/QuietGPT](https://github.com/pdsdm/QuietGPT), distributed under the MIT License. Sharky is an independent product with its own name, icon, bundle identifier, and branding. It selectively recreates useful design patterns rather than importing the entire upstream app and its model/runtime dependencies.

When upstream source is incorporated, its MIT license and all applicable third-party notices must be retained. Fonts, model weights, model data, and other bundled materials may have separate licenses.

## Build and signing

The XcodeGen project definition resolves the llama.cpp runtime and the GitHub Actions workflow builds for the generic physical iPhone target. The workflow uploads both the unsigned .app and an unsigned .ipa archive with the correct Payload structure. The IPA archive is not directly installable until it is signed. Device signing requires a valid signing identity and provisioning setup. Never commit certificates, private keys, provisioning profiles, or API tokens.

## Development principles

- Keep changes small, reviewable, and tested where practical.
- Treat project files and model output as untrusted input.
- Keep file operations inside the selected project root.
- Require explicit approval for destructive or broad edits.
- Never claim a build or IPA succeeded until the workflow confirms it.
