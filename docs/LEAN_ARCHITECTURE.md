# Sharky AI: lean, free-first architecture

## Product definition

Sharky is an iPhone-first iOS app studio with an Appwright-style workflow: describe an app, let an agent plan and edit a real project, inspect changes, see build feedback, and export an IPA after a successful signed build. It is not a general-purpose chat wrapper.

## Non-negotiable constraints

- No paid API, subscription, credits, or paid hosting requirement.
- The base iOS app never ships multi-gigabyte language models.
- Local models are optional downloads, not mandatory IPA content.
- Proposed file changes are reviewable before application.
- A source tree is not a build; a simulator build is not an installable IPA.
- Use free GitHub-hosted macOS runners where available, subject to public-repository Actions limits and Apple signing requirements.

## Three layers

### Sharky Core
SwiftUI shell, QuietGPT-inspired design language, project picker, safe workspace file access, source viewer/editor, task history, agent plans and approvals, diffs, execution log, and GitHub integration. AI provider interface stays provider-neutral and optional.

### Optional AI engines
Prefer local inference where practical or free/open models downloaded on demand. Remote endpoints are optional and user-configured. Never claim a hosted free tier is permanent. A model manager must disclose download size, storage, license, and deletion controls. Do not embed model weights in the IPA.

### Build engine
GitHub Actions macOS workflow for Xcode builds. Validate with unsigned simulator builds first. Device archive and IPA export require signing configuration. Signing credentials belong in GitHub Actions secrets, never in the repository. Signulous installation remains user-controlled.

## QuietGPT reuse strategy

Use QuietGPT as a visual and interaction reference, not a wholesale source import. Recreate only the useful palette, typography, spring motion, restrained surfaces, capsule controls, status indicators, and selected animation patterns. Do not import its keyboard extension, calendar, contacts, reminders, personal-assistant integrations, bundled model resources, llama.cpp framework, or unrelated chat runtime into Sharky Core.

The initial Sharky theme is a small independent implementation inspired by the reference and avoids QuietGPT's model/runtime dependency graph.

## Security

- Treat project files and model output as untrusted.
- Keep file operations inside the selected project root.
- Show diffs before applying edits and require approval for destructive changes.
- Never execute arbitrary shell commands on iPhone.
- Run builds in isolated CI. Do not expose signing secrets to untrusted pull requests.
- Store tokens in Keychain or GitHub Actions secrets, never source files.

## Milestones

1. Foundation: native app target, shell, theme, workspace browser.
2. Project intake: Files document picker, security-scoped access, persistence.
3. Editor: source editor, tabs, search, diff viewer, safe save.
4. Agent protocol: provider-neutral interface, plan, approvals, patch application.
5. GitHub: repository selection, source sync, commit and push with approval.
6. Build CI: macOS simulator build, logs, artifact retrieval.
7. Signed IPA: user-configured signing assets and IPA export.
8. Optional local AI: downloadable model catalog with honest storage and hardware requirements.

## Current status

Workspace models and a root-confined file store exist. The workspace browser is present but project import is not wired. The initial app shell and design tokens are being added. No AI provider is connected, and no Xcode build or IPA has yet been verified.
