# Google Drive backup setup

Drive backup uploads a normal Daily You backup archive (the database plus the
image folder) to the Drive **application data folder**. That folder is private
to this app: it does not show up in the user's Drive, no other app can read it,
and the app never requests access to anything else in the account. The only
scope requested is `drive.appdata`.

This document covers what has to be configured before that works, and how to
supply it from GitHub Actions.

## The part that surprises most people

There is **no client secret to embed in the app**. Android OAuth clients do not
have one. Google identifies the app by two things instead:

1. its **package name** — `com.demizo.daily_you`, and
2. the **SHA-1 fingerprint of the certificate the APK was signed with**.

Two consequences follow, and they are the whole story:

- **Drive sign-in only works in a build signed with the registered
  certificate.** A debug build, or a release build signed with a different
  keystore, will fail to authorize no matter what else is correct. This is why
  the signing keystore, not an API credential, is the important secret in CI.
- **One value still has to reach the app at build time**: the *Web* client ID.
  `google_sign_in` 7.x signs in through Android's Credential Manager, which
  refuses to start without a `serverClientId`. It is not a secret in the
  cryptographic sense — it ships inside every copy of the app — but it is
  passed in at build time rather than committed, so a fork builds cleanly
  without inheriting someone else's Google project.

A build without that value still compiles and runs. The Drive settings page
reports that the build has no client ID and offers nothing else, rather than
failing at the sign-in prompt.

## 1. Create the Google Cloud project

1. Open the [Google Cloud Console](https://console.cloud.google.com/) and
   create a project (or pick an existing one).
2. **APIs & Services → Library →** enable **Google Drive API**.
3. **APIs & Services → OAuth consent screen**:
   - User type **External**, unless everyone is in one Workspace org.
   - Fill in app name, support email, and developer contact.
   - **Scopes →** add `.../auth/drive.appdata`. It is a
     [non-sensitive scope](https://developers.google.com/drive/api/guides/api-specific-auth),
     so it does **not** require Google's security review — this is the main
     practical reason to back up to the app folder rather than to the user's
     visible Drive.
   - While the consent screen is in **Testing**, only accounts listed under
     **Test users** can sign in. Publish it when you want anyone to.

## 2. Create the two OAuth clients

Both live in the same project, under **APIs & Services → Credentials → Create
credentials → OAuth client ID**.

### a. Android client — authorizes the Drive scope

- Application type: **Android**
- Package name: `com.demizo.daily_you`
- SHA-1: the fingerprint of your **release** keystore (see below)

Create one of these for *every* certificate you sign with. If you also want
Drive to work in local debug builds, add a second Android client for the debug
keystore's SHA-1 (`~/.android/debug.keystore`, password `android`).

### b. Web client — required by Credential Manager

- Application type: **Web application**
- No redirect URIs are needed for this use.
- Copy the **Client ID**. This is the `GOOGLE_SERVER_CLIENT_ID` value.

### Getting the SHA-1 fingerprint

From a keystore file:

```sh
keytool -list -v -keystore path/to/keystore.jks -alias YOUR_ALIAS
```

Read the `SHA1:` line under *Certificate fingerprints*.

> If you distribute through Google Play with **Play App Signing**, Play
> re-signs the app, so the fingerprint that matters is the one under
> **Play Console → Release → Setup → App signing → App signing key
> certificate**, not your upload key.

## 3. Add the GitHub secrets

**Settings → Secrets and variables → Actions → New repository secret.**

| Secret | Required | What it is |
| --- | --- | --- |
| `GOOGLE_SERVER_CLIENT_ID` | for Drive | The **Web** client ID from step 2b |
| `ANDROID_KEYSTORE_BASE64` | for a signed build | The release keystore, base64-encoded |
| `ANDROID_KEYSTORE_PASSWORD` | for a signed build | Keystore password |
| `ANDROID_KEY_ALIAS` | for a signed build | Key alias inside the keystore |
| `ANDROID_KEY_PASSWORD` | for a signed build | Password for that alias |

Encode the keystore as a single line:

```sh
base64 -w 0 keystore.jks > keystore.b64   # macOS: base64 -i keystore.jks -o keystore.b64
```

Paste the contents of `keystore.b64` as `ANDROID_KEYSTORE_BASE64`, then delete
the file. Never commit the keystore or its passwords.

## 4. What the workflow does with them

`.github/workflows/build.yml` already reads all five:

- `GOOGLE_SERVER_CLIENT_ID` is passed through as
  `--dart-define=GOOGLE_SERVER_CLIENT_ID=…`, which is where the app's
  `String.fromEnvironment` picks it up.
- The keystore secrets are written to `android/app/keystore.jks` and
  `android/key.properties`, which the existing Gradle signing config already
  reads, and both files are deleted afterwards.

Every secret is optional to *building*. With none set, the workflow still
produces the unsigned `fdroid` APK; the signed `independent` APK and working
Drive sign-in appear once the secrets are added.

## 5. Verifying

Install the **signed** APK on a device, then **Settings → Backup & Restore →
Google Drive → Connect Google Drive**.

If sign-in fails, it is almost always one of:

| Symptom | Cause |
| --- | --- |
| Page says the build has no client ID | `GOOGLE_SERVER_CLIENT_ID` was not passed at build time |
| Sign-in sheet appears, then fails | SHA-1 of the signing certificate is not registered, or the package name does not match |
| Sign-in works, backup does not | Drive API not enabled, or `drive.appdata` missing from the consent screen |
| Only some accounts can sign in | Consent screen still in *Testing*; add the account as a test user or publish |

## A note for F-Droid builds

`google_sign_in` depends on Google Play Services, which is proprietary.
F-Droid's inclusion policy does not allow that in the builds it compiles, so
the Drive feature is a consideration for that distribution channel
specifically. The code is written so this is not fatal: the settings entry is
Android-only and a build with no `GOOGLE_SERVER_CLIENT_ID` — which is what an
F-Droid build would be — reports the feature as unavailable rather than
breaking. Fully removing the dependency for that channel would take a
flavour-specific source set, which this change does not attempt.
