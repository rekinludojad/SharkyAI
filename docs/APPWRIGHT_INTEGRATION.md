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

SharkyAI keeps its own brand, visual system and product direction. Appwright supplies the managed project model, AgentKit UI, SDK setup, compile/link/package foundation and LiveContainer runtime; Sharky owns the local inference adapter, review gate, run controls and iPhone-facing experience.

### Integrated in the current branch

- Appwright is pinned as a reviewed Git submodule; `EditRunKit`, `AgentKit` and `AgentKitUI` are linked to the Sharky app target.
- Managed SwiftUI projects use Appwright's `ProjectStore` and starter templates.
- The workspace can open the Appwright chat UI for a managed project.
- `SharkyLlamaAgentBackend` adapts local GGUF inference to AgentKit's backend protocol. It does not call a hosted model API or require an API key.
- The chat host is retained for the view-model lifetime, and chat deltas are forwarded into the AgentKit UI.
- The chat policy offers six tools: `list_files`, `read_file`, `grep_files`, `write_file`, `edit_file` and `build`. Delete, asset, package, network, test and run tools remain unavailable.
- `SharkyLlamaAgentBackend` intercepts `write_file` and `edit_file` tool calls before returning them to AgentKit. For these two calls it deliberately returns a normal final text turn instead of a `.toolUse` block, so AgentKit's internal `ProjectToolExecutor` never receives or executes the mutation.
- The intercepted input is validated with AgentKit's `ToolValidator`. `write_file` replaces an existing registered source or proposes a new root-level app Swift source; `edit_file` uses AgentKit's exact-match `FileEdits` implementation. Both read complete UTF-8 source contents through Sharky's path- and symlink-confined workspace store. No arbitrary 40 KB file ceiling is imposed; actual prompt and generation fit are governed by the selected GGUF model's trained context and the device's available memory. Managed Appwright projects additionally require every path to be a root-level source listed in `project.json`'s `fileOrder`; orphaned Swift files and `Tests/` paths are rejected. The same manifest membership check runs again at apply and Undo time. New files are not written during planning. Each proposal captures the exact persisted `fileOrder` snapshot. At approval, Sharky verifies that snapshot, the path, the case-insensitive name collision state, and the complete on-disk source inventory. It creates the file exclusively (no overwrite) and updates Appwright's persisted manifest through its guarded library adapter. The adapter intentionally avoids `ProjectStore.addFile()` and `deleteFile()` during this transaction because both call `load()`, which reconciles on-disk Swift files and can silently adopt an unrelated orphan. `Tests/` paths, nested paths and orphaned on-disk files are rejected; the creation preflight refuses a project containing unregistered root-level Swift sources so Appwright's `load()` reconciliation cannot adopt them as a side effect.
- The backend converts the validated result into a pending `SharkyFileChange`, dispatches it to the chat host, and automatically opens the proposal review screen. The user can inspect the complete original and replacement, select the file, and explicitly apply it.
- Approved changes are applied only by `SharkyWorkspaceStore.applyApprovedChanges`: it verifies every original file still matches the proposal before the first write, writes atomically, records backups, and supports conflict-checked Undo. No content is written when the tool call is intercepted.
- The chat toolbar still exposes a **Propose edits** action for free-form multi-file plans. Sharky scans eligible project source files, ranks them against the user's request, and selects complete relevant files within the local context budget. There is no fixed eight-file or five-edit ceiling; the number and size of coherent changes are bounded by the selected model's actual context window, device memory and the review/apply transaction. AgentKit tool-generated proposals and manually generated project plans share the same review and apply screen.
- `SharkyAppwrightAgentBuilder` adapts AgentKit's `AgentBuilding` contract to Appwright's real `BuildService`. Workspace builds and AgentKit builds share one `SharkyAppwrightBuildEngine`, one `BuildService` actor/slot and one persisted build counter. Compile/link failures are mapped into AgentKit diagnostics; busy, setup, missing-SDK, restart, package and dependency outcomes remain explicit unavailable results instead of false success.
- The build tool compiles, links and packages a temporary `.app` only. It does not launch a guest, sign, or export an IPA. The workspace Build Activity screen reports phase/package progress and diagnostics.
- The iOS SDK manager uses Appwright's `SDKLibrary`, `SDKSetupModel`, `SDKInstaller`, `SDKIndexLoader` and `SDKLocator`. The compiler path now also links `ToolchainKit.xcframework` and includes Appwright's `Runner`, `BuildService`, `BuildPackages`, `BuildPhaseTimer`, `GuestPackager`, `Memory`, `SpawnProbe` and `ToolchainLock` source files. It downloads the pinned device SDK and Testing component from Apple's download service after an in-app sign-in, supports pause/resume/cancel, accepts a compatible Appwright slice ZIP, selects a default SDK and refuses deletion of the active default when another installed SDK could replace it.
- The Xcode build script stages the exact 27.2 and 27.3 device index JSON files, plus the 27.3 Swift Testing component index, from the pinned submodule into the app's `SDKIndex` resources. CI verifies the copies match upstream byte-for-byte. The catalog does not define a separate 27.2 Testing component.
- The SDK installer and compiler now share `ToolchainLock.gate`, preventing SDK replacement while a build is using it. The Build screen invokes Appwright's `.app` build mode and stores the temporary guest app under the Appwright run directory. It does not launch the app, inject it into LiveContainer, sign it or export an IPA. This path still requires CI compilation and physical-iPhone validation before it can be called operational.
- AgentKit chat history, checkpoints and Undo are presented through the upstream chat UI. The narrow `write_file` / `edit_file` capability is proposal-only: calls are intercepted before the upstream executor, and manifest membership, path confinement and stale contents are checked again at approval time.

- Appwright's `LiveContainerShared` framework, `ZSign` dynamic library and `LiveProcess.appex` are now declared as Sharky XcodeGen targets. The host-side `LCRuntimeHost` Objective-C shim and bridging header are linked into the app target, and the LiveContainer privacy/URL metadata is added to the generated app and extension plists.
- `SharkyLiveContainerRuntime` adapts Appwright's signing and guest-host controller to a narrow Sharky API. It installs the temporary build output with Appwright's `GuestInstaller`, signs and verifies it with the imported identity, then hosts the guest scene in Sharky. The MVP intentionally omits Appwright's advanced guest automation, screenshots, tests, and notification handling.
- The Build Activity screen now exposes an on-device `.p12` picker and password sheet. `P12FileReader` performs the coordinated, size-limited read; the embedded ZSign reader validates the certificate; `CertificateKeychain` stores the certificate/password pair through a Sharky-specific Keychain service with `WhenUnlockedThisDeviceOnly` accessibility. No certificate bytes or password are sent to GitHub or logged.
- The Run button is shown only after a successful temporary `.app` build. It checks for a valid imported certificate and an embedded LiveProcess extension before installing/signing/launching. The user can stop the guest by dismissing the hosted scene.
- This runtime and import integration is source-wired, not yet validated on a physical iPhone. The current CI run must compile the new native targets and app target before the integration can be treated as buildable.

### Large-project context and local inference

- Project discovery scans all eligible text sources while excluding generated output, dependency/vendor trees, hidden state and symlink escapes. It ranks candidate files against the current request using path and content matches, then loads only the highest-ranked complete files that fit the retrieval budget. The scanner keeps candidate metadata rather than holding every source file in memory.
- The retrieval budget is a separate working-set setting, not a project-size or file-count ceiling. The current review UI requests a 32 KB source slice; the workspace API accepts a caller-selected byte budget. Large projects remain searchable even when only the most relevant slice is sent to the model for one task.
- The local inference engine reads the selected GGUF model's trained context and architecture metadata at load time. It estimates the F16 key/value cache footprint from embedding/head/layer dimensions, reserves a conservative share of device memory, and never configures a context larger than the model's trained limit. If context allocation fails, it retries with progressively smaller contexts.
- Prompt tokenization uses the actual model tokenizer. A request that does not fit is rejected rather than silently cut off. Prompt evaluation runs in bounded batches (currently 512 tokens per batch), so batch size is not a cap on total prompt size. Output is capped to the remaining actual context.
- The default generation target scales to one third of the actual context (with a 512-token floor), then is clipped to the precise remaining prompt budget. Callers may request a different target, but they cannot exceed the remaining model context.
- Multi-file project proposals have no fixed file-count, request-character, or per-file 40 KB ceiling. The number and size of proposed changes are bounded by the actual model context, available device memory, and the complete source that was retrieved. Changes remain review-gated and conflict-checked before any write.
- Chat history keeps as many complete recent messages as fit the pre-tokenization history budget instead of dropping everything older than a fixed eight-message count. The GGUF tokenizer remains the final authority on inference fit.

### Remaining engineering stages

1. **Agent maintenance:** review-gated replacement, exact-match edits, new root-level app Swift source creation, multi-file approval, and conflict-checked Undo are implemented. Agent-driven delete remains disabled; add it only with an equally narrow manifest-aware transaction.
2. **Native build validation:** confirm the complete app, LiveContainer framework, ZSign library and LiveProcess extension compile in CI; then validate the on-device Swift compiler on a physical iPhone.
3. **Guest runtime validation:** verify certificate import, guest install, signing, first-scene presentation, stop and relaunch on a physical iPhone. Fix any entitlements, signing or iOS-version constraints discovered there.
4. **Build/repair loop:** AgentKit receives real compile/link diagnostics from Appwright's shared BuildService. Add the bounded repair cycle that turns those diagnostics into reviewed proposals with explicit approval and rollback.
5. **IPA export:** only after guest launch and signing are stable, integrate Appwright's IPA exporter and a user-facing export flow.
6. **End-to-end device validation:** test create → edit → build → run → stop → export on a physical iPhone before calling the workflow complete.

The current state is a source-level integration milestone, not a finished on-device IDE. The guest runtime and certificate import code have not yet passed CI or physical-device validation. Keep the agent's capabilities narrow until each host handler is implemented and tested.
 
## Toolchain and build constraints

Upstream currently documents Xcode 27.2, XcodeGen, prebuilt compiler assets, Apple SDK components copied from the local Xcode installation, and additional LiveContainer dependencies. Its source build guide describes roughly 60 GB of free disk for rebuilding the compiler toolchain. A GitHub Actions runner can test the Swift package, but that alone does not prove that the full on-device compiler/runtime works.

No IPA export or signing job is part of the current development workflow. CI currently checks the pinned Appwright source/notices, runs the EditRunKit package tests, and builds Sharky for a generic physical-iPhone target with the compiler resources bundled. The app-target test bundle is compile-checked with `build-for-testing`; that step does not execute the Sharky unit tests. A green CI run still does not replace physical-iPhone validation of the on-device compiler or guest runtime.
The pinned Appwright revision contains one preview-driver test fixture that must finish both the discarded in-flight build and the new build requested after the project pane is reopened. The CI job applies a small downstream patch to that test fixture before running the full package suite. It changes test code only: the pinned Appwright production sources and submodule commit remain untouched. The patch is version-guarded and fails closed if the expected upstream test text changes.


## Licensing

Appwright and the combined host/runtime are distributed under AGPL-3.0-only. Preserve upstream copyright notices and third-party license files. See the repository's `LICENSE`, `NOTICE`, `THIRD_PARTY_NOTICES.md`, and the pinned submodule's own license inventory.
