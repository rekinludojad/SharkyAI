# Sharky AI 🦈

**A native iPhone coding workspace built around a local-first AI agent.**

Sharky AI is an experimental SwiftUI application for inspecting, creating, editing, and maintaining native Apple-platform projects from an iPhone.

## Project status

The repository now contains the imported SwiftUI application foundation, keyboard extension, design system, local inference integration, supporting resources, and upstream tests. The foundation is derived from [QuietGPT](https://github.com/pdsdm/QuietGPT), with source code retained under its MIT license. Sharky AI is an independent project and does not use the QuietGPT name, icon, or branding.

The current branch, `foundation/import-quietgpt`, is the integration branch for the initial source migration. It is not yet a tested IPA release.

## Product direction

- Native SwiftUI interface preserving the upstream app's interaction and visual foundations, with independent Sharky AI identity.
- Local-first AI where supported by the device and available Apple frameworks.
- A coding agent that can inspect a project, explain code, plan changes, propose patches, and apply approved edits.
- Project workspace with local folder import, file navigation, code editing, and project context using query-matched source snippets and bounded retrieval.
- On-device project planning and multi-file exact-text edit proposals with review, explicit apply, and automatic backups.
- GitHub repository browsing and controlled file operations.
- Build and export workflows through macOS CI runners where a local iPhone toolchain is unavailable.
- Clear separation between local inference and optional network-backed services.

## Current foundation

| Area | Imported foundation |
|---|---|
| App | SwiftUI application, app lifecycle, onboarding, settings |
| Design | Theme, typography, motion, haptics, Liquid/Metal visual components |
| AI | Core ML text engine, llama.cpp integration, Apple Foundation Models fallback |
| Chat | Streaming chat, history, markdown/code blocks, tool routing |
| Agent | Existing web agent and tool execution patterns; initial on-device code-edit proposal engine |
| Coding workspace | Local project import, file browser, editor, save, and proposal review UI |
| Keyboard | Custom keyboard extension and shared rewrite engine |
| Tests | Upstream XCTest suite, renamed to Sharky AI targets |
| Build | XcodeGen project definition and llama.cpp build script |

The current coding workspace and local edit proposal engine are an early foundation. They are not yet a full autonomous coding agent: they do not run shell commands, invoke Xcode, use remote coding models, or perform Git operations.

## Build requirements and constraints

The upstream foundation targets **iOS 26+** and requires **Xcode 26+** to build. It uses Apple on-device intelligence frameworks, Core ML model resources, and a `llama.cpp` framework compiled for Apple platforms.

An iPhone-only workflow can edit code and trigger remote builds, but a general-purpose iOS SDK toolchain and signing environment cannot be assumed to run locally on iOS. Sharky AI will use macOS CI runners for Xcode builds and IPA artifact export. Signing must be validated against the selected Apple team, provisioning profile, certificate, and distribution method.

A successful CI build, signing step, or IPA export will only be reported after the workflow has actually completed and its artifact has been checked.

## Repository layout

- `SharkyAI/` — main iOS application source.
- `SharkyAIKeyboard/` — keyboard extension source.
- `SharkyAITests/` — unit and feature tests.
- `Rewrite/` — shared text rewriting, typography, and keyboard support.
- `Config/` — app/extension property lists, entitlements, and build settings.
- `Convert/` — model conversion and embedding utilities.
- `docs/` — privacy, licensing, model, and technical documentation.
- `scripts/` — build and development utilities.
- `project.yml` — XcodeGen project definition.

Generated Xcode projects, build outputs, model bundles, and signing materials are not committed by default.

See [docs/BUILDING.md](docs/BUILDING.md) for native build instructions and [docs/CODING_AGENT.md](docs/CODING_AGENT.md) for the coding agent's context limits, edit safety, and current restrictions.

## Development principles

1. Preserve working upstream behavior before refactoring.
2. Keep changes small, reviewable, and covered by tests where practical.
3. Review diffs before allowing an agent to modify project files.
4. Never commit signing certificates, private keys, provisioning profiles, API keys, or personal credentials.
5. Treat generated model files and build outputs as artifacts, not source.
6. Make network access and permission use explicit.
7. Do not claim that a build, test, signing operation, or IPA export succeeded unless the workflow reports success.

## Roadmap

- [x] Create the Sharky AI repository.
- [x] Audit the upstream source and licensing boundaries.
- [x] Import the reusable app, keyboard, design system, tests, and build scripts.
- [x] Rename source folders, Xcode targets, and bundle identifiers for Sharky AI.
- [ ] Validate XcodeGen output and compile the imported foundation on macOS CI.
- [ ] Restore/create original Sharky AI app icon and verify all bundled resources.
- [ ] Add the coding-agent orchestrator and project context engine.
- [ ] Add a project browser and code editor.
- [ ] Add safe diff review, patching, and rollback.
- [ ] Add GitHub integration with least-privilege permissions.
- [ ] Add signed IPA export and verify installability on a physical iPhone.

## Upstream attribution and licenses

The initial source foundation comes from [pdsdm/QuietGPT](https://github.com/pdsdm/QuietGPT). Its source code is distributed under the MIT License. The upstream license explicitly excludes the QuietGPT name and icon and requires modified or redistributed versions to use a different name, icon, and bundle identifier without implying endorsement.

The original MIT license is retained in [LICENSE](LICENSE). Third-party notices and licenses are retained under `docs/licenses/` and `Rewrite/Fonts/`. Bundled fonts, model weights, model data, and other third-party materials retain their own licenses. Do not remove or replace those notices.

## Security

Do not upload certificates, private keys, provisioning profiles, personal tokens, or credentials to this repository. Use GitHub Secrets for CI signing material and restrict repository permissions to the minimum needed.

## License

See [LICENSE](LICENSE) and the bundled third-party notices for applicable terms. Sharky AI branding is independent and is not associated with or endorsed by the QuietGPT author.
