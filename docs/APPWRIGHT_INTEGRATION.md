# Appwright integration in SharkyAI

## Pinned upstream

SharkyAI tracks Appwright as a Git submodule at `Vendor/Appwright`, pinned to upstream commit:

`1bc4ef31494c67aecc2c69fdc706c04ce4c3247a`

Upstream: https://github.com/blackpaw-studio/appwright

The pin is intentional. Do not follow upstream `main` implicitly: update the submodule only after reviewing its source changes, dependency notices, build requirements, and license inventory.

## What is being integrated

Appwright is a complete on-device iOS development environment, not just an IPA exporter. Its relevant layers are:

1. `host/EditRunKit`: project model, source import, SDK catalog and installation, build inputs, diagnostics, signing-certificate handling, guest packaging and export logic.
2. `host/Sources`: iOS host application, project editor, agent UI, build orchestration, runtime wiring and settings.
3. `vendor/LiveContainer`: guest-app execution runtime and supporting native code.
4. `work/dist` generated toolchain resources: Swift/LLVM compiler framework, Clang resources and platform-specific macro plugins. These are generated or fetched by upstream scripts and are not present in a normal source checkout.

## Integration strategy

SharkyAI keeps its own brand, visual system and product direction. The intended architecture is to adopt Appwright's proven project/build/runtime foundation while bringing the SharkyAI workspace and local-AI coding experience into that host.

The first integration step pins the full upstream source as a submodule and adds a CI test lane for the reusable `EditRunKit` package. This is source integration and a test foundation, not yet a claim that the Appwright guest runtime or compiler is wired into the SharkyAI app.

The next engineering stages are:

- Map SharkyAI's local coding agent and review/undo workflow to Appwright's `AgentChat`, checkpoints and project editing interfaces.
- Bring up Appwright's host runtime and guest-launch extension with all required native dependencies.
- Replace the Appwright-facing UI with SharkyAI's own shell while preserving the functional project editor, build pipeline and runtime.
- Add the on-device SDK/toolchain setup and certificate-import screens to SharkyAI.
- Validate a complete create → edit → build → launch loop on a physical iPhone.

## Toolchain and build constraints

Upstream currently documents Xcode 27.2, XcodeGen, prebuilt compiler assets, Apple SDK components copied from the local Xcode installation, and additional LiveContainer dependencies. Its source build guide describes roughly 60 GB of free disk for rebuilding the compiler toolchain. A GitHub Actions runner can test the Swift package, but that alone does not prove that the full on-device compiler/runtime works.

No IPA export or signing job is part of the current development workflow. The existing Sharky app build remains a separate baseline check until the Appwright host is fully wired.

## Licensing

Appwright and the combined host/runtime are distributed under AGPL-3.0-only. Preserve upstream copyright notices and third-party license files. See the repository's `LICENSE`, `NOTICE`, `THIRD_PARTY_NOTICES.md`, and the pinned submodule's own license inventory.
