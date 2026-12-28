# Sharky AI 🦈

**A native iPhone coding workspace built around an on-device AI agent.**

Sharky AI is an experimental SwiftUI application focused on helping developers explore, create, understand, and maintain native Apple-platform projects from an iPhone.

## Project status

This repository is in the foundation and porting phase. The initial application foundation is derived from [QuietGPT](https://github.com/pdsdm/QuietGPT), with its MIT-licensed source code retained under the original license. Sharky AI is an independent project: it does not use the QuietGPT name, icon, or branding.

The first milestone is to preserve the proven iOS app foundation and design language, then add a coding-agent workflow in carefully tested layers.

## Product direction

- Native SwiftUI interface, retaining the visual language and interaction quality of the upstream app while introducing Sharky AI branding.
- Local-first AI where supported by the device and available Apple frameworks.
- A coding agent that can inspect a project, explain code, propose changes, produce reviewable diffs, and apply approved edits.
- Project workspace with file navigation, syntax-aware editing, search, and project context.
- GitHub repository browsing and controlled file operations.
- Build and export workflows through supported macOS CI runners where local iPhone compilation is not available.
- Clear separation between local inference and optional network-backed services.

## Important build notes

Sharky AI is an iOS application, not an Xcode replacement running entirely on iPhone. The upstream foundation currently targets iOS 26+ and uses Xcode 26+ for development. Some upstream capabilities rely on Apple's on-device intelligence frameworks, Core ML model resources, and a llama.cpp framework built for Apple platforms.

An iPhone-only workflow can edit code and trigger remote builds, but a general-purpose iOS SDK toolchain and signing environment cannot be assumed to run locally on iOS. Build and IPA export support will be implemented around GitHub Actions/macOS runners and must be validated against each signing and provisioning setup.

## Repository layout

The repository will retain the upstream app foundation and progressively introduce Sharky-specific modules:

- QuietGPT/ — upstream app source during the initial migration; branding and target names will be migrated to Sharky AI.
- Rewrite/ — shared text and keyboard functionality from the upstream app.
- QuietGPTKeyboard/ — upstream keyboard extension, to be renamed as part of the target migration.
- QuietGPTTests/ — upstream tests, to be renamed and extended.
- Config/, project.yml, scripts/ — project configuration and build tooling.
- Sharky/ — planned Sharky AI agent, project workspace, code intelligence, and GitHub modules.

The temporary upstream folder names are intentional until the project-file and source-reference migration is completed atomically.

## Upstream attribution and licenses

The initial source foundation comes from [pdsdm/QuietGPT](https://github.com/pdsdm/QuietGPT). Its source code is distributed under the MIT License. The upstream license explicitly excludes the QuietGPT name and icon and requires modified or redistributed versions to use a different name, icon, and bundle identifier without implying endorsement.

The upstream MIT license and third-party notices must remain in this repository. Bundled fonts, model weights, model data, and other third-party materials retain their own licenses. Do not remove or replace those notices.

## Development principles

1. Preserve working upstream behavior before refactoring.
2. Keep changes small, reviewable, and covered by tests where practical.
3. Never commit signing certificates, private keys, provisioning profiles, API keys, or personal credentials.
4. Treat generated model files and build outputs as artifacts, not source.
5. Be explicit about network access, local inference, permissions, and privacy.
6. Do not claim that a build, test, signing operation, or IPA export succeeded unless the workflow actually reports success.

## Roadmap

- [x] Create the Sharky AI repository.
- [x] Audit the upstream source and licensing boundaries.
- [ ] Import the reusable upstream application foundation.
- [ ] Rebrand app and extension targets, bundle identifiers, permissions, and assets.
- [ ] Add the Sharky AI agent architecture and tool execution layer.
- [ ] Add a project browser and code editor.
- [ ] Add safe diff review and file patching.
- [ ] Add GitHub integration.
- [ ] Add macOS CI build and IPA artifact export.
- [ ] Validate on a physical iPhone.

## License

See LICENSE and the bundled third-party notices for the applicable terms. Sharky AI branding is independent and is not associated with or endorsed by the QuietGPT author.
