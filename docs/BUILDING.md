# Building Sharky AI

## Requirements

- macOS with Xcode 26 or later.
- iOS 26 SDK or later.
- XcodeGen.
- CMake for the bundled llama.cpp framework build.

The app targets iOS 26+. Local inference also depends on the device's supported Apple on-device intelligence features and separately generated model resources.

## Generate the Xcode project

From the repository root:

```sh
brew install xcodegen cmake
./scripts/build-llama.sh
xcodegen generate
open SharkyAI.xcodeproj
```

The generated `SharkyAI.xcodeproj` and `Vendor/llama.xcframework` are build artifacts and are not committed.

## Run tests

```sh
xcodebuild test \
  -project SharkyAI.xcodeproj \
  -scheme SharkyAI \
  -destination 'platform=iOS Simulator,name=iPhone 17 Pro' \
  CODE_SIGNING_ALLOWED=NO
```

The GitHub Actions workflow runs the same XcodeGen and XCTest validation on macOS.

## Model resources

The upstream text engine expects model bundles under:

- `Convert/bundles/lfm3-lut8-step-app`
- `Convert/bundles/granite-embed-app`

These generated bundles are not included in the source import. Debug builds can run without embedding them, but a complete Release build requires the generated resources. Check the upstream conversion scripts and the individual model licenses before generating or distributing model files.

## Signing and IPA export

A signed IPA is not yet produced by this repository. Signing requires a valid Apple team, matching bundle identifiers, provisioning profiles, and a compatible certificate. Never commit signing material. A future CI export workflow must use GitHub Secrets and verify the resulting IPA before calling it installable.
