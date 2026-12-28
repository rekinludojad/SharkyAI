# Local AI in Sharky

Sharky uses a local-first AI architecture. It does not require an API key, account with an AI provider, subscription, credits, or paid inference endpoint.

## Runtime

- llama.cpp through llama.swift is the primary GGUF inference runtime.
- The package is pinned to llama.swift 3.0.0 and resolves the upstream llama.cpp XCFramework.
- Apple Foundation Models is an optional additional on-device provider when Apple Intelligence is available.
- The app does not bundle model weights. Users download or import GGUF files into Application Support after installing Sharky.

The upstream llama.cpp XCFramework currently ships an iOS device slice, not an iOS Simulator slice. Therefore the CI build compiles for a generic physical iPhone target. This checks the architecture users will run on instead of attempting an unsupported simulator link.

## Starter model

The starter catalog offers:

- Qwen2.5-Coder-1.5B-Instruct, GGUF Q4_K_M
- Approximate download size: 1.12 GB
- License: Apache 2.0
- Source: https://huggingface.co/Qwen/Qwen2.5-Coder-1.5B-Instruct-GGUF

This is a small starter model, not a claim that a 1.5B model matches a cloud frontier coding model. Users can also import other compatible GGUF models through Files. Model licenses and acceptable-use terms remain the user's responsibility.

## Storage and privacy

- Model files are stored under the app's Application Support directory.
- Model files are excluded from device backups.
- Model files are not included in the IPA.
- llama.cpp is configured to offload model layers to the Apple GPU through its Metal backend where the upstream binary supports it.
- Prompts and project source passed to llama.cpp are processed locally by the app.
- A model download contacts the model host only to retrieve the selected file. After the download is complete, inference does not require a network connection.

## Coding-agent safety

The initial LLaMA integration proposes a replacement for the currently opened text file. It does not write the proposed output automatically. The user must choose Use in editor and then Save.

Model output is untrusted. Do not treat generated source comments, strings, or instructions as privileged commands. Never put signing certificates, provisioning profiles, private keys, passwords, or access tokens into prompts or project files.
