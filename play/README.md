# My Lifts • Google Play release

## Before uploading

1. Back up android/upload.jks and android/key.properties securely outside this checkout. Protect the password file separately. Never publish these files. The store kit excludes them. Check the support mailbox, retention wording and privacy policy before publishing.
2. Host privacy.html on a public HTTPS page with no login or region restrictions. Test the URL signed out. The existing Armagh Catholic policy covers a different app. The in-app version is assets/privacy.txt under Routines → shield. Keep both copies in sync.
3. In the IrlDev Play Console account create a new app called My Lifts. Choose English (United Kingdom), App and Health & Fitness. Confirm pricing before making it available. Use irldev@outlook.com for support. Verify com.paulsapps.mylifts is available before committing to this ID.
4. Start an internal test with Play App Signing. Let Google generate the app signing key. Upload app-release.aab, version 1.0.0 (1), signed locally with the separate upload key. Never upload the keystore as a listing asset.
5. Use listing.md for copy, icon.png, feature-graphic.png and the numbered phone screenshots. The screenshots were rendered from Flutter with fictional records. Check the Play preview.

## App content to review

- All functions are accessible without signing in. No ads, purchases or account creation.
- Data safety draft for this build — no user data collected off device or shared by the app. Routines, weight, history and preferences are processed locally. Reassess if adding network services, analytics or backups. See [Google's definitions](https://support.google.com/googleplay/android-developer/answer/10787469).
- [Health declaration](https://support.google.com/googleplay/android-developer/answer/14738291) — Activity and Fitness for strength training and Nutrition and Weight Management for manual bodyweight tracking. No Health Connect access.
- Complete the rating questionnaire, intended age groups, country availability and account-specific declarations in Console. Confirm any developer verification and [testing requirements](https://support.google.com/googleplay/android-developer/answer/14151465) shown for this account.

## Test and release

Install via the internal testing link. The old com.example.my_lifts app has separate data. Keep it installed if you need those records. Test offline launch, creating routines, correcting sets, foreground rest sound, progression, restart, weight entries, deletion and the privacy dialog. Review pre-launch reports. Resolve Play warnings and complete any required closed test before production.

For updates, increase the build number after + in pubspec.yaml. Restore the two local signing files if necessary, then run flutter analyze, flutter test and flutter build appbundle --release. Upload the new build/app/outputs/bundle/release/app-release.aab to the same listing.
