# CitizenFlood direct APK distribution

Google Play listing is optional for this distribution path. The project builds a signed APK and hosts it over HTTPS; visitors download it and approve Android's installation prompt. Signing identifies the publisher and enables updates signed by the same key. It does not certify scientific validity or constitute Google verification.

## Published legacy release (historical record)

The user authorized the existing real Supabase backend during standalone API development. Its origin is `https://eaxekwlmvpvftpgxiwlu.supabase.co`; the app receives its public/publishable client key at build time. APK values are extractable. Never supply service-role keys, database credentials or private signing inputs as Dart defines.

Anonymous reporting and optional email sign-in remain legacy CitizenFlood behavior. The future shared verified account/standalone API flows are not included in this release. No invented observations or measurements are seeded. Production build configuration is read from the existing ignored legacy `env.json`; the release script rejects placeholder origins and private server keys. Unit/CI fixtures remain isolated from distributable builds and operational data.

## Signing custody

The first key (certificate `7ba47c17…43ee9`, used only for 1.0.0) was lost. On 2026-12-14 the owner approved a replacement, used from 1.1.0 onwards. Anyone with 1.0.0 must uninstall it before installing a newer version.

The current key is in `~/.local/share/monash-platform/signing/` on the release machine, outside Git, with owner-only permissions: `citizenflood-release.jks` (alias `citizenflood-release`), `release-password` and the public `certificate-sha256`. Never put the key or password in the app, Git, CI or chat.

The owner must keep an independent backup of that whole folder. Losing it again means every user must reinstall. Do not replace the key during routine builds.

An installed development APK signed with Android's debug key cannot be updated with the new project key. Such users must remove the development copy and install the release. Removing it clears local app/session state; authenticated server records are not deleted by uninstalling the APK. Preserve useful account access before replacing a development installation.

## Build and verify a release

Public client settings are in `apps/citizenflood/production-config.json`; no secret belongs there.

1. Increase `version` in `apps/citizenflood/pubspec.yaml` and push a `release/android-<version>` branch. The `android-release` workflow builds a candidate signed with a throwaway key.
2. Download the `citizenflood-candidate` artifact, then sign and verify it with the real key on the release machine:

   ```sh
   uv run --locked python scripts/build_android_release.py \
     --config apps/citizenflood/production-config.json \
     --signing-dir ~/.local/share/monash-platform/signing \
     --candidate app-release.apk --android-sdk ~/Android/Sdk --java-home "$JAVA_HOME" \
     --version 1.1.0 --version-code 3 --published-at YYYY-MM-DD \
     --artifact-url https://monash-citizenflood-downloads.vercel.app/releases/1.1.0-3/citizenflood.apk
   ```

3. Upload the APK, then copy `build/release-manifest.json` to `apps/dashboard/src/releases/current.json` and push. The workflow downloads that APK, checks its size and checksum, and opens it in an emulator.

On an x86-64 machine, `--flutter PATH` builds locally instead of using `--candidate`.

Choose the actual release date and immutable artifact URL. The builder requires a versionCode greater than the dashboard's currently published code (2); update the candidate's name/code if another release has since shipped. Preserve the existing signing identity. Do not overwrite the public manifest/download until signature, runtime, fresh-install/upgrade, account-switch privacy, location, report/photo retry and backend acceptance all pass. Historical 1.0.0/code 2 evidence remains in `android-release-1.0.0.json`; reproduce it only from its historical source/tooling revision.


Gradle's resolved app task graph refuses release tasks when project signing inputs are absent, including generic `assemble`/`build` entry points. Debug CI can still compile without the release key. The builder verifies the APK signature and exact project certificate, package ID, version, minimum Android API, byte size and SHA-256. A build alone does not demonstrate launch, backend behavior or successful user installation.

## Publication

APK hosting is a separate static Vercel project (`monash-citizenflood-downloads`); the website remains `monash-water-platform`. Use immutable version paths, retain prior artifacts for updates/rollback, and serve the APK directly with attachment and package MIME headers. No Vercel Function proxies the file. Move these files to independent object storage or a standalone HTTPS server later without changing signing identity.

After signature/runtime/download verification, add the derived manifest to the dashboard release module and deploy the website. Verify an unauthenticated download's size and SHA-256 match the local verified APK before enabling the installation button. Future releases need increasing versionCode, the same signer, install/update checks and accurate release notes.

Current Android developer-verification and device-policy requirements can affect installation by target region. Follow official installation prompts; signing does not bypass verification, Play Protect or managed-device restrictions.

Sources: [Flutter Android release](https://docs.flutter.dev/deployment/android), [Android signing](https://developer.android.com/studio/publish/app-signing), [Android developer verification](https://developer.android.com/developer-verification/guides).

## Verification record, 2026-10-03

The signed version 1.0.0 (versionCode 2) built successfully with Flutter 3.44.7. Signature, exact release certificate, package/version/minimum API and derived checksum passed. Generic unsigned release task selection failed as intended; debug task selection remained available. All 65 Python tests and 9 dashboard tests passed, with lint/build and the public portal browser contract passing. A fresh review found no remaining material code defects. Android runtime and hosted download evidence are recorded in the release record after those checks finish.
