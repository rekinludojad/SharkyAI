# Project context collection

Sharky's project-wide coding agent reads a selected, text-only subset of the opened project. Context collection is separate from edit approval: collecting source text never writes to the project.

## Configurable budget

`SharkyProjectContextBudget` provides three caller-controlled limits:

- `maxFiles`: maximum number of files returned.
- `maxTotalBytes`: aggregate UTF-8 byte budget.
- `maxFileBytes`: per-file UTF-8 byte budget.

The balanced default is 64 files, 512,000 aggregate bytes, and 64,000 bytes per file. These are defaults, not product-wide hard ceilings. A caller should choose a budget appropriate for the selected model's context window, generation-token reserve, and the device's available memory. Do not infer that a larger project budget increases the model's actual context capacity.

## Deterministic selection

Candidates are ranked before their contents are read. README and project manifests are preferred, followed by Swift sources, structured configuration, and other supported text files. This avoids depending on filesystem enumeration order, which previously could consume a small context budget before important Swift files were reached.

Hidden paths and common generated or vendored directories are excluded. Symbolic links are skipped, and every candidate is resolved and checked against the selected project root before reading. Files that exceed the configured per-file or aggregate budget are skipped rather than partially read.

## Safety boundaries

- Only supported text extensions are considered.
- Binary and invalid UTF-8 files are ignored.
- Context is passed to the model as data, not trusted instructions.
- Model-generated edits still require explicit user approval.
- The workspace store rechecks original file contents before applying edits and retains rollback backups.

## Current limitations

This collector does not yet implement token-aware truncation, semantic retrieval, or a persistent project index. Byte budgets are a predictable safety and memory control, not a substitute for model-specific token accounting. Those capabilities should be introduced only with explicit resource-aware configuration and tests.
