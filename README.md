# Sharky AI 🦈

**A native iPhone coding workspace built around an AI coding agent.**

Sharky AI is an experimental SwiftUI application for exploring, creating, understanding, and maintaining native Apple-platform projects from an iPhone.

## Project status

The repository currently contains the initial Sharky-specific workspace and agent data foundations. The QuietGPT application source has been audited but has **not yet been imported**. The next major milestone is a careful, license-compliant port of its reusable iOS application foundation and visual language.

Sharky AI is an independent project. It will not use the QuietGPT name, icon, or branding.

## Product direction

- Preserve the visual language, motion, components, and interaction quality of QuietGPT while introducing Sharky AI branding.
- Local-first AI where supported by the device and available Apple frameworks.
- A coding agent that can inspect projects, explain code, propose changes, produce reviewable diffs, and apply explicitly approved edits.
- A project workspace with file navigation, syntax-aware editing, search, and project context.
- GitHub repository browsing and controlled file operations.
- Remote macOS builds, signing, and IPA export through GitHub Actions.
- Clear separation between local inference and optional network-backed services.

## Current implementation

- [x] Repository created and upstream source/licensing audited.
- [x] Workspace project and file models.
- [x] Project-root constrained file browsing and UTF-8 read/write service.
- [x] Agent action, approval, and proposed-file-change models.
- [x] First SwiftUI workspace browser/preview screen.
- [ ] Connect the workspace to the iOS document picker and security-scoped folders.
- [ ] Import and validate the reusable QuietGPT application foundation.
- [ ] Rebrand app and extension targets, bundle identifiers, permissions, and assets.
- [ ] Add a syntax-aware editor, search, and diff review UI.
- [ ] Add the agent runtime and tool execution layer.
- [ ] Add GitHub integration.
- [ ] Add macOS CI build, signing configuration, and IPA artifact export.
- [ ] Validate on a physical iPhone.

## Build architecture

Sharky AI is an iOS application, not an Xcode replacement running entirely on iPhone. A general-purpose iOS SDK toolchain and signing environment cannot be assumed to run locally on iOS. The intended iPhone-only workflow is to edit and manage projects on-device, then trigger builds on supported macOS CI runners.

Build, signing, and IPA export must be validated against each signing and provisioning setup. No successful build or export should be claimed until a real workflow reports success.

## Upstream attribution and licenses

The planned application foundation is [pdsdm/QuietGPT](https://github.com/pdsdm/QuietGPT), distributed under the MIT License. Its license and third-party notices must be retained when source is imported. The upstream license excludes the QuietGPT name and icon and requires modified or redistributed versions to use different branding and bundle identifiers without implying endorsement.

Bundled fonts, model weights, model data, and other third-party materials retain their own licenses. Do not remove or replace those notices.

## Development principles

1. Preserve working upstream behavior before refactoring.
2. Keep changes small, reviewable, and covered by tests where practical.
3. Require explicit approval before applying AI-proposed project edits.
4. Never commit signing certificates, private keys, provisioning profiles, API keys, or personal credentials.
5. Treat generated model files and build outputs as artifacts, not source.
6. Be explicit about network access, local inference, permissions, and privacy.

## License

See the upstream MIT license and bundled third-party notices when the application foundation is imported. Sharky AI branding is independent and is not associated with or endorsed by the QuietGPT author.
