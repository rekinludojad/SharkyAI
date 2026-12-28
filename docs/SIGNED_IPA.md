# Signed IPA export

The regular iOS Build workflow creates an unsigned app and an unsigned IPA archive. A separate manually triggered workflow can create an ad-hoc signed IPA when the repository owner supplies a matching Apple Distribution certificate and provisioning profile.

## Required GitHub Actions repository secrets

Configure these in **Settings → Secrets and variables → Actions → New repository secret**:

- \`IOS_TEAM_ID\`: the Apple Developer Team ID.
- \`IOS_DISTRIBUTION_CERTIFICATE_BASE64\`: the base64-encoded \`.p12\` distribution certificate.
- \`IOS_DISTRIBUTION_CERTIFICATE_PASSWORD\`: the password used to export that \`.p12\`.
- \`IOS_PROVISIONING_PROFILE_BASE64\`: the base64-encoded ad-hoc provisioning profile for \`app.sharky.ios\`.

The profile must match the bundle identifier and include the devices that should install the app. An ad-hoc profile cannot install on devices that are not registered in that profile.

To encode files locally before adding them as secrets:

\`\`\`bash
base64 -i distribution.p12 | pbcopy
base64 -i Sharky.mobileprovision | pbcopy
\`\`\`

Do not commit the certificate, profile, password, or their base64 contents to the repository.

## Run

Open **Actions → Signed iOS IPA → Run workflow**. If the secrets are valid, the workflow archives and exports the signed IPA as the \`Sharky-iOS-Signed-AdHoc-IPA\` artifact.

The workflow does not create certificates, register devices, or bypass Apple signing requirements. If using a third-party signing service such as Signulous, use that service's own supported signing flow instead of sharing its private signing material with GitHub.
