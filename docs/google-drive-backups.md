# Google Drive backups for UangKu

**Save to Google Drive** checks the selected account’s private app data folder. The ready dialog shows the account and automatic discovery status. **Done** closes the dialog without saving. **Back up now** uses the lock setting and password entered on the cloud card. Saving again to that Drive account replaces its `UangKu.uangku` backup. Google Drive is the only cloud service integrated into backup and restore.

Each card has its own **Lock backup** switch, enabled by default. Enter and confirm a password of at least eight characters before saving. Keep the password somewhere safe. Turning off the lock creates an unencrypted file that anyone with the file can read. Both formats use the `.uangku` extension. Earlier encrypted files still require their original passwords.

**Restore from Google Drive** checks the same account and shows the backup date and size. After preview confirmation, locked backups require a password before download. Unlocked backups skip password entry. The app validates the file and shows wallet and transaction counts for confirmation before writing data.

**Upload backup file** uses the system file picker. Use this for older exports, including backups manually saved to Google Drive, iCloud Drive or another provider. The app reads the selected file locally. Files access works without configuring Google sign-in.

## Settings in backups and phone transfers

Local files, Google Drive and QR transfers use the same snapshot. It includes the profile name and avatar, theme, language, time format, default currency, wallet opening mode, last and pinned wallets, saved loan contacts and the first day of the week when set. New snapshots also include the app icon and privacy screen on phones that support them. Backup dates and file picker locations stay on each phone.

- First setup and **Fully replace** restore the profile and settings automatically.
- **Merge** keeps the current profile and settings by default. Select **Restore profile and settings** to use the backup’s preferences while merging records. Pinned and last wallets follow their matching accounts on the receiving phone.
- Restoring an enabled privacy screen turns protection on. An existing privacy screen stays on even if the source had it off. You can turn it off in Settings.
- Earlier backups still restore. If a backup lacks the native appearance settings, the phone keeps its current icon and privacy screen.

## Restoring after a database change

Installed databases, backup files, Google Drive and phone transfers use the same [migration history](../lib/core/database/schema_migrations.dart). The app upgrades installed data in a transaction. For an older backup it reconstructs the original tables in memory, validates the file, then runs the remaining steps before preview. Both merge and full replacement use the upgraded rows. The original file stays unchanged.

An older app rejects files from a newer database schema. Update the receiving app before trying again. An incomplete layout or an unsupported conversion also stops restore before it changes the database.

Transaction photos travel with the database in attachment order. Each JPEG can be up to 192 KiB. The encoded photos count toward the 32 MB backup limit. A merge retains existing transactions and their local photo choices. A full restore replaces them with the backup copies.

### When changing the schema

1. Update the Drift tables and regenerate with `dart run build_runner build`.
2. Append **one group** of SQL statements to `appMigrations`. Each group increments `schemaVersion` automatically. Leave released groups and [the schema 1 definitions](../lib/core/database/initial_schema.dart) unchanged.
3. Run `flutter test test/backup_test.dart`. It compares the migration history with a fresh install, restores a [schema 1 file](../test/fixtures/backup_v1.json) and checks both restore modes. Add assertions for any data conversions.

For example, adding an optional wallet nickname would require this group in `appMigrations`.

```dart
['ALTER TABLE wallets ADD COLUMN nickname TEXT'],
```

Use one statement per string. Include any backfill in the same group. Steps must work on empty tables as well as existing data because the reader replays earlier steps to reconstruct each file's layout. Keep indexes, views and triggers in `sql_objects.dart`. UangKu rebuilds them after the table changes. When adding a new relationship or changing the identity of a record, check how [merge](../lib/services/backup/backup_merge.dart) remaps its IDs.

## Google Cloud project

1. In the [Google Cloud console](https://console.cloud.google.com/), select one project for both mobile platforms and enable the Google Drive API.
2. Configure the Google Auth Platform consent screen and request the [Drive app data scope](https://developers.google.com/workspace/drive/api/guides/appdata) `https://www.googleapis.com/auth/drive.appdata`. Add your test accounts if the project is in testing.
3. Register the OAuth clients below in that same project. Keep the project consistent across builds so the app can find backups made on another phone. Only public client IDs belong in the app.

## Android

Create an Android OAuth client for `com.andrew.uangku` with the SHA-1 of the APK signing certificate. From the `android` folder, run `.\gradlew.bat :app:signingReport` to find the local certificate fingerprint. Register a separate Android client for each signing certificate, including the Play app signing certificate when distributing through Google Play.

Android also needs a **Web application** OAuth client in the same Google Cloud project. In Google Auth Platform → Clients, open or create a Web application client. Copy its public client ID for the [server client ID](https://pub.dev/packages/google_sign_in_android) in [drive_backups.dart](../lib/services/backup/drive_backups.dart). Leave the Android client registered for the package and SHA-1. The two IDs must be different.

If checking a downloaded [OAuth config](https://googleapis.github.io/google-api-python-client/docs/client-secrets.html), use `web.client_id`. An `installed.client_id` is the wrong type for this field. Keep any client secret and the downloaded file out of source control and app assets.

Ordinary `flutter run` and `flutter build apk --release` builds use UangKu’s Web application client by default. To override it at build time, replace the example ID below. An explicitly empty ID disables Android Google sign-in for that build. The regular file picker works without Google sign-in.

```powershell
flutter run --dart-define=GOOGLE_WEB_CLIENT_ID=123456789-example.apps.googleusercontent.com
flutter build apk --release --dart-define=GOOGLE_WEB_CLIENT_ID=123456789-example.apps.googleusercontent.com
```

## iOS

Create an [iOS OAuth client](https://pub.dev/packages/google_sign_in_ios) for bundle ID `com.andrew.uangku`. In `ios/Flutter/GoogleSignIn.xcconfig`, replace `unconfigured` with the part of that client ID before `.apps.googleusercontent.com`. For example, use `GOOGLE_IOS_CLIENT_PREFIX = 123456789-example`. The Runner plist uses this value for both the client ID and the callback URL scheme. Rebuild on macOS.

## Troubleshooting after account selection

The message includes a short code. Share just that code when reporting a failure. It identifies the step and, when available, Google's HTTP status. Keep passwords, tokens and backup files private.

| Example code | What to check |
|---|---|
| `signIn-unknownError` or `signIn-unknownError-28444-oauthClient` | Sign-in did not return an account to UangKu. Check the Web client ID, Android package and signing certificate before changing Drive access. A Google account notification alone does not prove that UangKu received credentials. |
| `authorize-unknownError` | Google Sign-In could not finish granting Drive access. Check the OAuth audience, test account and Android signing certificate in the same project as the Web client. |
| `lookup-403-apiDisabled` | Enable Google Drive API in the project that owns the OAuth clients. |
| `lookup-403-permission` | Check the `drive.appdata` permission and allow access to UangKu backups. Full Drive access is unnecessary. |
| `lookup-403-request` | Google rejected the lookup without a recognized reason. Check Drive API metrics and any organization restrictions before changing permissions. |
| `lookup-401-session` | Sign in again. During a read, UangKu can clear a rejected token and retry once with the same account if Google provides fresh authorization. |
| `lookup` with a connection warning | The request could not reach Drive or timed out. Try another network. |

The `download` and `upload` prefixes identify file transfers after lookup. A failed lookup stops the save before any upload begins.

## Device check

1. Use test data and enter and confirm a password on the cloud card, then choose **Save to Google Drive**. Choose an account, check the ready screen, then choose **Back up now**.
2. On a fresh install, choose **Restore backup → Restore from Google Drive** and select that account. Check the source, date and size. **Skip for now** should return to the method list.
3. Reopen the preview, choose **Restore backup**, enter the password and check the counts before confirming. In Settings, verify the choice between merging and replacing data.
4. Select a different account without a backup and verify that **Try another account** opens account selection again.
5. Check that **Upload backup file** opens Files and accepts a phone backup without Google sign-in.
6. Repeat with **Lock backup** turned off using test data. Check that restore skips password entry and waits for confirmation.
