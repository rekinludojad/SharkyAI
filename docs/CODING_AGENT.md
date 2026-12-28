# Coding agent

## Current design

The coding workspace is built around three local components:

- `ProjectWorkspace` imports and stores a project in the app's private Application Support directory.
- `CodingAgentEngine` uses Apple's on-device Foundation Models framework to create a plan and propose edits from a bounded set of project files.
- `CodingAgentSheet` presents the plan and exact replacements. The user must confirm before any file is changed.

The coding agent does not use a remote model API in this workflow.

## Project import boundaries

To keep imports bounded and avoid copying sensitive build material, the importer:

- Copies at most 100 MB and 5,000 files.
- Skips individual files larger than 10 MB.
- Skips Git metadata, build folders, dependency folders, compiled app/framework bundles, and common archive/model artifacts.
- Excludes signing credentials and secret files such as `.p12`, `.p8`, `.mobileprovision`, `.key`, `.pem`, and `.env`.
- Preserves ordinary source files and bounded binary assets such as images in asset catalogs.

The editor exposes UTF-8 text files up to 512 KB. The model context currently includes at most 8 relevant files with a combined budget of about 24,000 characters.

## Edit safety

The model proposes exact text replacements, not shell commands or arbitrary scripts. Before applying a proposal, the workspace:

1. Rejects duplicate paths and empty expected text.
2. Resolves every relative path inside the selected project.
3. Rejects path traversal and symbolic links.
4. Requires every proposed path to be one of the files actually supplied to the model.\n5. Reads the current file and requires the expected text to occur exactly once.
6. Creates backups in Sharky AI's private Application Support storage, outside the imported repository.
7. Writes each updated file atomically. If a later write fails, already-written files are restored from their in-memory originals.

The user reviews the proposed replacements and explicitly confirms application. The agent cannot create or delete files, run commands, access the network, or sign an app.

## Current limitations

- Project context is bounded and is not a full semantic index.
- The model does not yet invoke Xcode, run XCTest, or repair compiler diagnostics automatically.
- Git operations and remote repository synchronization are not yet part of this coding workflow.
- File creation/deletion and broad refactors are intentionally not enabled.
- A generated proposal is not proof that the result compiles. Build and test validation remain separate steps.
