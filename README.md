# Passdown

## Setup

1. Copy `Config/Example.xcconfig` to `Config/Debug.xcconfig` and `Config/Release.xcconfig`.
2. `USE_DUMMY_DATA = YES` (the default) runs the whole app on in-memory sample data. Nothing else is needed.
3. For live mode (`USE_DUMMY_DATA = NO`), download the iOS app's `GoogleService-Info.plist` from the Firebase console (project `passdown-dc06f`, Project settings, Your apps) and put it in `Passdown/Resources/`. It is git-ignored because the repo is public.

Live mode starts Firebase, but the Firebase-backed services aren't built yet, so screens that need the backend say it isn't connected.

## Tests

- App: run the `Passdown` scheme's tests in Xcode or with `xcodebuild test`. Every UI test runs on dummy data.
- Firestore rules: `npm --prefix firebase install`, then `firebase emulators:exec --only firestore --project demo-passdown "npm --prefix firebase test"`. Needs Java and the Firebase CLI, and never touches the real project.

## Firebase

- `firebase/firestore.rules` and `firebase/firestore.indexes.json` deploy with `firebase deploy --only firestore`.
- Only free (Spark plan) features are used: Firestore and email/password sign-in. Phone sign-in and Cloud Storage need the paid Blaze plan.
