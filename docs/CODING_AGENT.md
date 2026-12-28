# Coding agent

## Current design

The coding workspace is built around three local components:

- `ProjectWorkspace` imports and stores a project in the app's private Application Support directory.
- `CodingAgentEngine` uses Apple's on-device Foundation Models framework to create a plan and propose edits from a bounded set of project files.
- `CodingAgentSheet` presents the plan and exact replacements. The user must confirm before any file is changed.

The coding agent does not use a remote model API in this workflow.

## Project import boundaries

To keep imports bounded and avoid copying sensitive build material, the importer:

- Copies at most 2 GB and 30,000 files, with bounded incremental copying.
- Skips individual files larger than 50 MB.
- Skips Git metadata, build folders, dependency folders, compiled app/framework bundles, and common archive/model artifacts.
- Excludes signing credentials and secret files such as `.p12`, `.p8`, `.mobileprovision`, `.key`, `.pem`, and `.env`.
- Preserves ordinary source files and bounded binary assets such as images in asset catalogs.

The editor exposes UTF-8 text files up to 5 MB. The model retrieves query-matched line windows from up to 400 candidate source files, returning up to 24 relevant files within a 48,000-character context budget. Large binary assets are retained in the imported project but never passed to the language model.

## Edit safety

The model proposes exact text replacements, not shell commands or arbitrary scripts. Before applying a proposal, the workspace:

1. Rejects duplicate paths and empty expected text.
2. Resolves every relative path inside the selected project.
3. Rejects path traversal and symbolic links.
4. Requires every proposed path to be one of the files actually supplied to the model.
5. Reads the current file and requires the expected text to occur exactly once.
6. Creates backups in Sharky AI's private Application Support storage, outside the imported repository.
7. Writes each updated file atomically. If a later write fails, already-written files are restored from their in-memory originals.

The user reviews the proposed replacements and explicitly confirms application. The agent cannot create or delete files, run commands, access the network, or sign an app.

## Current limitations

- Project context is bounded and uses lexical query matching with nearby line windows. It is not yet a persistent semantic/vector index, and very large projects may require more advanced indexing.
- The model does not yet invoke Xcode, run XCTest, or repair compiler diagnostics automatically.
- Git operations and remote repository synchronization are not yet part of this coding workflow.
- File creation/deletion and broad refactors are intentionally not enabled.
- A generated proposal is not proof that the result compiles. Build and test validation remain separate steps.
