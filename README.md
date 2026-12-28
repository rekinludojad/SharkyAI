# Sharky AI 🦈

**An iPhone-first AI app studio for building real iOS projects.**

Sharky is being designed around an Appwright-style workflow: describe an app, let an agent plan and edit a real Swift project, review every change, run an iOS build, and retrieve an IPA after signing is configured.

## Product rules

- Free-first: no paid API, subscription, credits, or paid hosting requirement.
- No mandatory model downloads and no multi-gigabyte model weights inside the base IPA.
- Optional local AI engines can be downloaded on demand.
- Real project files, reviewable diffs, and explicit approval for edits.
- Build status must be honest: source code, simulator builds, and signed device IPAs are different deliverables.
- iPhone is the control surface; GitHub-hosted macOS runners provide the Xcode build environment.

## Current implementation

- [x] Repository and QuietGPT upstream/license audit.
- [x] Workspace project/file models and root-confined file store.
- [x] Agent action, approval, and proposed-change models.
- [x] Initial workspace browser and text preview.
- [x] Lightweight native SwiftUI app entry point and Sharky design tokens.
- [x] Initial app-studio home screen and navigation shell.
- [x] XcodeGen project definition.
- [x] GitHub Actions workflow for an unsigned iOS Simulator build.
- [x] Free-first architecture and delivery plan in [docs/LEAN_ARCHITECTURE.md](docs/LEAN_ARCHITECTURE.md).
- [ ] Connect the iOS Files document picker and security-scoped folders.
- [ ] Add source editor, tabs, search, and diff review.
- [ ] Add provider-neutral coding agent protocol and safe patch application.
- [ ] Add GitHub repository sync with explicit commit/push approval.
- [ ] Validate the simulator workflow and fix any compiler issues.
- [ ] Add user-configured signing and IPA export.
- [ ] Validate on a physical iPhone.

## Architecture

Sharky has three intentionally separate layers:

1. **Core app:** SwiftUI interface, workspace, editor, project history, agent approvals, and GitHub.
2. **Optional AI engine:** local models or explicitly configured free endpoints. Model downloads are separate from the IPA.
3. **Build engine:** macOS CI for Xcode compilation, test logs, signing, and artifact delivery.

## QuietGPT inspiration and attribution

The planned visual and interaction reference is [pdsdm/QuietGPT](https://github.com/pdsdm/QuietGPT), which is distributed under the MIT License. Sharky is an independent product with its own name, icon, bundle identifier, and branding. We are selectively recreating useful design patterns rather than importing the entire upstream app and its model/runtime dependencies.

When upstream source is incorporated, its MIT license and all applicable third-party notices must be retained. Fonts, model weights, model data, and other bundled materials may have separate licenses.

## Build and signing

The repository includes an XcodeGen project definition and a GitHub Actions simulator-build workflow. The first CI target is an unsigned simulator build. A simulator app is not an installable iPhone IPA. Device archive and IPA export require a valid signing identity and provisioning setup, configured securely as CI secrets. Never commit certificates, private keys, provisioning profiles, or API tokens.

## Development principles

- Keep changes small, reviewable, and tested where practical.
- Treat project files and model output as untrusted input.
- Keep file operations inside the selected project root.
- Require explicit approval for destructive or broad edits.
- Never claim a build or IPA succeeded until the workflow confirms it.
