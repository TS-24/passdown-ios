# Passdown

## Setup

1. Copy `Config/Example.xcconfig` to `Config/Debug.xcconfig` and `Config/Release.xcconfig`.
2. `USE_DUMMY_DATA = YES` (the default) runs the whole app on in-memory sample data. Nothing else is needed.
3. For live mode (`USE_DUMMY_DATA = NO`), download the iOS app's `GoogleService-Info.plist` from the Firebase console (project `passdown-dc06f`, Project settings, Your apps) and put it in `Passdown/Resources/`. It is git-ignored because the repo is public.

Live mode signs students in with their school email and a password, then a verification link Firebase emails them. Everything runs on Firebase except AI search, which needs a server to hold its model key, so live mode hides it. Saved searches count new matches each time their list opens. Passdown sends no notifications, push or local.

### Campuses

Sign-up only accepts email domains of a campus in Firestore, and the security rules keep the app from writing campuses. Load them with the seed script:

1. In the Firebase console, open Project settings, Service accounts, and click Generate new private key. Save the key outside the repo.
2. `npm --prefix firebase install`
3. `GOOGLE_APPLICATION_CREDENTIALS=/path/to/key.json npm --prefix firebase run seed -- seed/gcc.json`

Running it again updates the campus in place. Delete the key when you're done; you can make a new one any time.

### Emulator mode

To try live mode without touching the real project, start the emulators and seed them:

```
firebase emulators:start --only auth,firestore --project demo-passdown
FIRESTORE_EMULATOR_HOST=127.0.0.1:8080 GCLOUD_PROJECT=demo-passdown npm --prefix firebase run seed -- seed/gcc.json
```

Then run a Debug build with the `-firebaseEmulators` launch argument (Product, Scheme, Edit Scheme, Arguments), which turns on live mode by itself. Verification emails aren't sent; the emulator prints each link in its log, and the Emulator UI (http://127.0.0.1:4000) lists them under Authentication.

## Tests

- App: run the `Passdown` scheme's tests in Xcode or with `xcodebuild test`. Every UI test runs on dummy data.
- Firestore rules: `npm --prefix firebase install`, then `firebase emulators:exec --only firestore --project demo-passdown "npm --prefix firebase test"`. Needs Java and the Firebase CLI, and never touches the real project.
- Firebase services and the live sign-up flow against the emulators and the real rules (`FirebaseServicesTests` and `FirebaseEmulatorUITests`, skipped otherwise):

  ```
  firebase emulators:exec --only auth,firestore --project demo-passdown \
    "npm --prefix firebase run seed -- seed/test-campus.json && TEST_RUNNER_PASSDOWN_FIREBASE_EMULATORS=1 xcodebuild test -scheme Passdown -destination 'platform=iOS Simulator,name=iPhone 17' -only-testing:PassdownTests/FirebaseServicesTests -only-testing:PassdownUITests/FirebaseEmulatorUITests"
  ```

## Firebase

- `firebase/firestore.rules` and `firebase/firestore.indexes.json` deploy with `firebase deploy --only firestore`.
- `firebase/hosting` is the website, deployed with `firebase deploy --only hosting`. Its only job is the invite page at `https://passdown-dc06f.web.app/invite/CODE`, which opens the app, since most messaging apps won't make a `passdown://` link tappable.
- Only free (Spark plan) features are used: Firestore and email/password sign-in with verification emails. Phone sign-in and Cloud Storage need the paid Blaze plan, so listing photos are stored as JPEG bytes in Firestore `photos` documents (at most 1,000,000 bytes each).

## Community members

Neighbors off campus join with an invite from a student, then wait for a moderator.

1. A student opens Profile, Invite a neighbor, and shares the link. Each student gets two invites per calendar month (UTC), and revoking an unused one doesn't give it back. An invite works once and expires after 14 days.
2. The neighbor opens the link, taps Open in Passdown (or enters the code under Get started, I'm a community member), signs up with an email and password, confirms the email, and enters their name. Their profile now waits with `verification` set to `pending`.
3. A moderator approves or turns them down in the Firebase console, as below. The neighbor taps Check status in the app.

Approved members see only the listings students share with Campus + community. They can claim, buy, or offer cash, but can't list or offer items.

### Moderating

1. In the Firebase console, open Firestore Database and the `profiles` collection.
2. Filter on `role` == `community` and `verification` == `pending`.
3. `invited_by` is the uid of the student who invited them; open `profiles/<that uid>` to see who it was.
4. Set `verification` to `community` to approve, or to `failed` to turn them down. The security rules let nobody but the console change it.

