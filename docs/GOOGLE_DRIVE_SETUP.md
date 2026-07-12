# Google Drive backup and private build configuration

NOOP uses Google Drive's hidden `appDataFolder` and the non-sensitive
`drive.appdata` OAuth scope. The Android app does **not** contain a Google client secret.
Google identifies an Android OAuth client by:

- application ID (`com.noop.brechard` for release, `com.noop.brechard.debug` for debug);
- the SHA-1 fingerprint of the certificate that signed that APK.

The OAuth client registration remains in Google Cloud Console. Access tokens are issued to each
user/device by Google Play services and are never written to this repository.

> Package migration: `com.noop.brechard` installs as a separate app from the former
> `com.noop.whoop`. Export a `.noopbak` from the old app and restore it into the new app before
> removing the old package. For a final migration snapshot, let **Sync now** finish, export the backup,
> and then stop using the old package; otherwise readings arriving after that point-in-time snapshot
> remain only in the old app. Current builds drain pending in-memory sensor buffers before every export,
> but no backup can include data recorded after the snapshot was created.

## Google Cloud Console

1. Create or select the NOOP Google Cloud project.
2. Enable the Google Drive API.
3. Complete Google Auth Platform branding/audience settings.
4. Add the maintainer account as a test user while integrating, then publish the OAuth audience to
   **Production**. Google expires test-user authorizations after seven days; production avoids that
   weekly reconnect. The `drive.appdata` scope is non-sensitive.
5. Create Android OAuth clients:
   - `com.noop.brechard.debug` with the local debug-key SHA-1 for development;
   - `com.noop.brechard` with the stable release-key SHA-1 for distributed APKs.
6. Do not create or commit a client secret for the Android app.

The local debug SHA-1 can be printed with:

```bash
keytool -list -v \
  -alias androiddebugkey \
  -keystore ~/.android/debug.keystore \
  -storepass android -keypass android
```

The release SHA-1 can be printed with:

```bash
keytool -list -v -keystore android/noop-release.jks -alias noop
```

## Enable Drive in a local build

```bash
cp android/noop.properties.example android/noop.properties
```

Then set:

```properties
googleDriveEnabled=true
```

`android/noop.properties` is git-ignored. It contains no OAuth secret; the flag simply prevents
forks that have not configured their own Google Cloud project from exposing a broken Drive button.

## Release signing

The release keystore is the sensitive identity of the Android app. Keep these files out of the
public repository:

- `android/noop-release.jks`
- `android/keystore.properties`

For local builds, copy `android/keystore.properties.example` and fill in the real values.

For GitHub Actions, configure these encrypted repository secrets:

- `ANDROID_KEYSTORE_BASE64`
- `ANDROID_KEYSTORE_PASSWORD`
- `ANDROID_KEY_ALIAS`
- `ANDROID_KEY_PASSWORD`

Configure the repository variable `NOOP_GOOGLE_DRIVE_ENABLED=true`.

To upload the keystore without printing it:

```bash
base64 < android/noop-release.jks | gh secret set ANDROID_KEYSTORE_BASE64
gh secret set ANDROID_KEYSTORE_PASSWORD
gh secret set ANDROID_KEY_ALIAS
gh secret set ANDROID_KEY_PASSWORD
gh variable set NOOP_GOOGLE_DRIVE_ENABLED --body true
```

GitHub Actions secrets are intentionally write-only: their names remain visible, but their values
cannot be downloaded later. This is ideal for building signed APKs from any laptop by triggering the
release workflow, but it is not a recoverable backup.

The primary maintainer also keeps the recoverable bundle in the private
`Brechard/noop-private` repository. It contains:

- `noop-release.jks`
- `keystore.properties`
- a short recovery README

Clone that private repository only on trusted machines, then copy the two signing files into the
public checkout's `android/` directory. This deliberately trades some separation of duties for the
requested multi-laptop recovery convenience: anyone who compromises the maintainer's GitHub account
could obtain both the password-protected key and its password. Keep strong GitHub 2FA enabled.

Never store either file in the public repository.

## Forks

Forks build with Google Drive disabled by default. A fork owner should:

1. choose their own application ID;
2. create their own Google Cloud project and Android OAuth clients;
3. use their own release signing key;
4. enable the feature through their local property or repository variable.

No fork receives access to another user's Drive files, tokens, signing key, or Google account.
