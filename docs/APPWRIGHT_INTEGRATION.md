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

SharkyAI keeps its own brand, visual system and product direction. Appwright supplies the managed project model, AgentKit UI, SDK setup, and compile/link/package foundation; Sharky owns the local inference adapter, review gate, and iPhone-facing experience. LiveContainer guest launch remains a separate runtime stage.

### Integrated in the current branch

- Appwright is pinned as a reviewed Git submodule; `EditRunKit`, `AgentKit` and `AgentKitUI` are linked to the Sharky app target.
- Managed SwiftUI projects use Appwright's `ProjectStore` and starter templates.
- The workspace can open the Appwright chat UI for a managed project.
- `SharkyLlamaAgentBackend` adapts local GGUF inference to AgentKit's backend protocol. It does not call a hosted model API or require an API key.
- The chat host is retained for the view-model lifetime, and chat deltas are forwarded into the AgentKit UI.
- The chat policy offers six tools: `list_files`, `read_file`, `grep_files`, `write_file`, `edit_file` and `build`. Delete, asset, package, network, test and run tools remain unavailable.
- `SharkyLlamaAgentBackend` intercepts `write_file` and `edit_file` tool calls before returning them to AgentKit. For these two calls it deliberately returns a normal final text turn instead of a `.toolUse` block, so AgentKit's internal `ProjectToolExecutor` never receives or executes the mutation.
- The intercepted input is validated with AgentKit's `ToolValidator`. `write_file` replaces an existing registered source or proposes a new root-level app Swift source; `edit_file` uses AgentKit's exact-match `FileEdits` implementation. Both are capped at 40 KB and read the original through Sharky's path- and symlink-confined workspace store. Managed Appwright projects additionally require every path to be a root-level source listed in `project.json`'s `fileOrder`; orphaned Swift files and `Tests/` paths are rejected. The same manifest membership check runs again at apply and Undo time. New files are not written during planning. Each proposal captures the exact persisted `fileOrder` snapshot. At approval, Sharky verifies that snapshot, the path, the case-insensitive name collision state, and the complete on-disk source inventory. It creates the file exclusively (no overwrite) and updates Appwright's persisted manifest through its guarded library adapter. The adapter intentionally avoids `ProjectStore.addFile()` and `deleteFile()` during this transaction because both call `load()`, which reconciles on-disk Swift files and can silently adopt an unrelated orphan. `Tests/` paths, nested paths and orphaned on-disk files are rejected; the creation preflight refuses a project containing unregistered root-level Swift sources so Appwright's `load()` reconciliation cannot adopt them as a side effect.
- The backend converts the validated result into a pending `SharkyFileChange`, dispatches it to the chat host, and automatically opens the proposal review screen. The user can inspect the complete original and replacement, select the file, and explicitly apply it.
- Approved changes are applied only by `SharkyWorkspaceStore.applyApprovedChanges`: it verifies every original file still matches the proposal before the first write, writes atomically, records backups, and supports conflict-checked Undo. No content is written when the tool call is intercepted.
- The chat toolbar still exposes a **Propose edits** action for free-form multi-file plans (up to 8 context files / 16 KB, up to 5 existing-file edits). AgentKit tool-generated proposals and manually generated project plans share the same review and apply screen.
- `SharkyAppwrightAgentBuilder` adapts AgentKit's `AgentBuilding` contract to Appwright's real `BuildService`. Workspace builds and AgentKit builds share one `SharkyAppwrightBuildEngine`, one `BuildService` actor/slot and one persisted build counter. Compile/link failures are mapped into AgentKit diagnostics; busy, setup, missing-SDK, restart, package and dependency outcomes remain explicit unavailable results instead of false success.
- The build tool compiles, links and packages a temporary `.app` only. It does not launch a guest, sign, or export an IPA. The workspace Build Activity screen reports phase/package progress and diagnostics.
- The iOS SDK manager uses Appwright's `SDKLibrary`, `SDKSetupModel`, `SDKInstaller`, `SDKIndexLoader` and `SDKLocator`. The compiler path now also links `ToolchainKit.xcframework` and includes Appwright's `Runner`, `BuildService`, `BuildPackages`, `BuildPhaseTimer`, `GuestPackager`, `Memory`, `SpawnProbe` and `ToolchainLock` source files. It downloads the pinned device SDK and Testing component from Apple's download service after an in-app sign-in, supports pause/resume/cancel, accepts a compatible Appwright slice ZIP, selects a default SDK and refuses deletion of the active default when another installed SDK could replace it.
- The Xcode build script stages the exact 27.2 and 27.3 device index JSON files, plus the 27.3 Swift Testing component index, from the pinned submodule into the app's `SDKIndex` resources. CI verifies the copies match upstream byte-for-byte. The catalog does not define a separate 27.2 Testing component.
- The SDK installer and compiler now share `ToolchainLock.gate`, preventing SDK replacement while a build is using it. The Build screen invokes Appwright's `.app` build mode and stores the temporary guest app under the Appwright run directory. It does not launch the app, inject it into LiveContainer, sign it or export an IPA. This path still requires CI compilation and physical-iPhone validation before it can be called operational.
- AgentKit chat history, checkpoints and Undo are presented through the upstream chat UI. The narrow `write_file` / `edit_file` capability is proposal-only: calls are intercepted before the upstream executor, and manifest membership, path confinement and stale contents are checked again at approval time.

### Remaining engineering stages

1. **Agent maintenance:** review-gated replacement, exact-match edits, new root-level app Swift source creation, multi-file approval, and conflict-checked Undo are implemented. Agent-driven delete remains disabled; add it only with an equally narrow manifest-aware transaction.
2. **Host runtime:** integrate Appwright's LiveContainer guest-launch extension and host runtime, then wire a controlled launch action.
3. **On-device toolchain validation:** ToolchainKit, Clang resources, macro plugins, and the shared Appwright compile/link/package path are connected in source. Confirm the full app build in CI and validate real compilation on a physical iPhone.
4. **Build/repair loop:** AgentKit receives real compile/link diagnostics from Appwright's shared BuildService. Add the bounded repair cycle that turns those diagnostics into reviewed proposals with explicit approval and rollback.
5. **Signing/export:** after the runtime is stable, add certificate import and validation, then IPA export using the user's own signing material.
6. **End-to-end device validation:** test create → edit → build → launch → sign/export on a physical iPhone before calling the workflow complete.

The current state is a source-level integration milestone, not a finished on-device IDE. Keep the agent's capabilities narrow until each host handler is implemented and tested.
 
## Toolchain and build constraints

Upstream currently documents Xcode 27.2, XcodeGen, prebuilt compiler assets, Apple SDK components copied from the local Xcode installation, and additional LiveContainer dependencies. Its source build guide describes roughly 60 GB of free disk for rebuilding the compiler toolchain. A GitHub Actions runner can test the Swift package, but that alone does not prove that the full on-device compiler/runtime works.

No IPA export or signing job is part of the current development workflow. CI currently checks the pinned Appwright source/notices, runs the EditRunKit package tests, and builds Sharky for a generic physical-iPhone target with the compiler resources bundled. The app-target test bundle is compile-checked with `build-for-testing`; that step does not execute the Sharky unit tests. A green CI run still does not replace physical-iPhone validation of the on-device compiler or guest runtime.
The pinned Appwright revision contains one preview-driver test fixture that must finish both the discarded in-flight build and the new build requested after the project pane is reopened. The CI job applies a small downstream patch to that test fixture before running the full package suite. It changes test code only: the pinned Appwright production sources and submodule commit remain untouched. The patch is version-guarded and fails closed if the expected upstream test text changes.


## Licensing

Appwright and the combined host/runtime are distributed under AGPL-3.0-only. Preserve upstream copyright notices and third-party license files. See the repository's `LICENSE`, `NOTICE`, `THIRD_PARTY_NOTICES.md`, and the pinned submodule's own license inventory.
