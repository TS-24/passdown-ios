// Campus email rules at sign-up, campus-scoped reads, and display-only profile edits.
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteField, doc, getDoc, serverTimestamp, setDoc, Timestamp, updateDoc } from 'firebase/firestore';
import { ids, profile, seed, setUpEnvironment, signedIn } from './fixtures.js';

let testEnv;
before(async () => { testEnv = await setUpEnvironment(); });
after(async () => { await testEnv.cleanup(); });
beforeEach(async () => { await seed(testEnv); });

describe('creating a profile', () => {
  test('a verified campus email creates a student profile on that campus', async () => {
    const db = signedIn(testEnv, 'user-tess', 'tess@northlake.edu');
    await assertSucceeds(setDoc(doc(db, 'profiles', 'user-tess'), profile('user-tess', ids.northlake)));
  });

  test('a campus subdomain email counts as that campus', async () => {
    const db = signedIn(testEnv, 'user-new', 'new.student@mail.northlake.edu');
    await assertSucceeds(setDoc(doc(db, 'profiles', 'user-new'), profile('user-new', ids.northlake)));
  });

  test('a non-campus email is rejected', async () => {
    const db = signedIn(testEnv, 'user-x', 'x@gmail.com');
    await assertFails(setDoc(doc(db, 'profiles', 'user-x'), profile('user-x', ids.northlake)));
  });

  test('an unverified email is rejected', async () => {
    const db = signedIn(testEnv, 'user-tess', 'tess@northlake.edu', { emailVerified: false });
    await assertFails(setDoc(doc(db, 'profiles', 'user-tess'), profile('user-tess', ids.northlake)));
  });

  test('the campus must be the one the email belongs to', async () => {
    const db = signedIn(testEnv, 'user-tess', 'tess@northlake.edu');
    await assertFails(setDoc(doc(db, 'profiles', 'user-tess'), profile('user-tess', ids.southport)));
  });

  test('nobody creates a profile for someone else', async () => {
    const db = signedIn(testEnv, 'user-tess', 'tess@northlake.edu');
    await assertFails(setDoc(doc(db, 'profiles', 'user-other'), profile('user-other', ids.northlake)));
  });

  test('a new profile cannot claim community role or verification', async () => {
    const db = signedIn(testEnv, 'user-tess', 'tess@northlake.edu');
    await assertFails(setDoc(doc(db, 'profiles', 'user-tess'), profile('user-tess', ids.northlake, { verification: 'community' })));
    await assertFails(setDoc(doc(db, 'profiles', 'user-tess'), profile('user-tess', ids.northlake, { role: 'community' })));
  });

  test('names follow the same rules as before', async () => {
    const db = signedIn(testEnv, 'user-tess', 'tess@northlake.edu');
    await assertFails(setDoc(doc(db, 'profiles', 'user-tess'), profile('user-tess', ids.northlake, { first_name: '   ' })));
    await assertFails(setDoc(doc(db, 'profiles', 'user-tess'), profile('user-tess', ids.northlake, { first_name: 'x'.repeat(31) })));
    await assertFails(setDoc(doc(db, 'profiles', 'user-tess'), profile('user-tess', ids.northlake, { last_initial: 'q' })));
    await assertFails(setDoc(doc(db, 'profiles', 'user-tess'), profile('user-tess', ids.northlake, { class_year: 1999 })));
  });

  test('a profile without a class year is fine', async () => {
    const db = signedIn(testEnv, 'user-tess', 'tess@northlake.edu');
    await assertSucceeds(setDoc(doc(db, 'profiles', 'user-tess'), profile('user-tess', ids.northlake, { class_year: null })));
  });
});

describe('reading profiles', () => {
  test('students read profiles on their own campus', async () => {
    const db = signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
    await assertSucceeds(getDoc(doc(db, 'profiles', ids.marcus)));
  });

  test('students cannot read profiles on another campus', async () => {
    const db = signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
    await assertFails(getDoc(doc(db, 'profiles', ids.sky)));
  });

  test('signed-out visitors cannot read profiles', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertFails(getDoc(doc(db, 'profiles', ids.jordan)));
  });
});

describe('editing profiles', () => {
  test('students edit their own display name', async () => {
    const db = signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
    await assertSucceeds(updateDoc(doc(db, 'profiles', ids.jordan), { first_name: 'Jordy', class_year: 2028 }));
  });

  test("students cannot edit someone else's profile", async () => {
    const db = signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
    await assertFails(updateDoc(doc(db, 'profiles', ids.marcus), { first_name: 'Hacked' }));
  });

  test('students cannot verify themselves or change campus', async () => {
    const db = signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
    await assertFails(updateDoc(doc(db, 'profiles', ids.jordan), { verification: 'community' }));
    await assertFails(updateDoc(doc(db, 'profiles', ids.jordan), { campus_id: ids.southport }));
  });
});

describe('deleting an account', () => {
  const jordan = () => signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
  const anonymized = (overrides = {}) => ({
    first_name: 'Former', last_initial: 'M', class_year: null, deleted_at: serverTimestamp(), ...overrides,
  });

  test('the owner clears their name and class year and marks the profile deleted', async () => {
    await assertSucceeds(updateDoc(doc(jordan(), 'profiles', ids.jordan), anonymized()));
  });

  test('a deleted profile keeps no name or class year', async () => {
    await assertFails(updateDoc(doc(jordan(), 'profiles', ids.jordan), anonymized({ first_name: 'Jordan' })));
    await assertFails(updateDoc(doc(jordan(), 'profiles', ids.jordan), anonymized({ class_year: 2027 })));
  });

  test('the deletion time is the server time', async () => {
    await assertFails(updateDoc(doc(jordan(), 'profiles', ids.jordan), anonymized({ deleted_at: Timestamp.fromDate(new Date('2020-01-01')) })));
  });

  test('a deleted profile stays deleted', async () => {
    await assertSucceeds(updateDoc(doc(jordan(), 'profiles', ids.jordan), anonymized()));
    await assertFails(updateDoc(doc(jordan(), 'profiles', ids.jordan), { first_name: 'Jordan' }));
    await assertFails(updateDoc(doc(jordan(), 'profiles', ids.jordan), { deleted_at: deleteField() }));
    await assertFails(updateDoc(doc(jordan(), 'profiles', ids.jordan), anonymized()));
  });

  test("nobody deletes someone else's profile", async () => {
    await assertFails(updateDoc(doc(jordan(), 'profiles', ids.marcus), anonymized()));
  });
});
