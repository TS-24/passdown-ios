// Community members join only with an invite from a student, who gets two a month, and wait as
// pending until a moderator approves them in the console. Approved members see the listings shared
// with the community and offer cash. They never list, and never offer items.
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp, setDoc, Timestamp, updateDoc, where, writeBatch } from 'firebase/firestore';
import { arrange, freeListing, ids, listing, offer, profile, seed, setUpEnvironment, signedIn } from './fixtures.js';

let testEnv;
before(async () => { testEnv = await setUpEnvironment(); });
after(async () => { await testEnv.cleanup(); });
beforeEach(async () => { await seed(testEnv); });

const code = 'ABCDEFGH23';
const dana = 'user-dana';
const linda = 'user-linda';
const shared = 'listing-shared';
const jordan = () => signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
const marcus = () => signedIn(testEnv, ids.marcus, 'marcus@northlake.edu');
const asDana = (options) => signedIn(testEnv, dana, 'dana@example.com', options);
const asLinda = () => signedIn(testEnv, linda, 'linda@example.com');
const thisMonth = () => ({ year: new Date().getUTCFullYear(), month: new Date().getUTCMonth() + 1 });

function invite(overrides = {}) {
  return { inviter_id: ids.jordan, inviter_name: 'Jordan Q.', campus_id: ids.northlake, created_at: Timestamp.now(), ...overrides };
}

// Jordan's invite with his quota bumped to `count`, in one batch as the app writes them.
function inviteBatch(db, inviteCode, { count = 1, fields = {}, quota = {} } = {}) {
  const batch = writeBatch(db);
  batch.set(doc(db, 'invites', inviteCode), invite({ created_at: serverTimestamp(), ...fields }));
  batch.set(doc(db, 'invite_quotas', ids.jordan), { ...thisMonth(), count, last_invite_code: inviteCode, ...quota });
  return batch;
}

function communityProfile(uid, overrides = {}) {
  return {
    id: uid, campus_id: ids.northlake, role: 'community', first_name: 'Dana', last_initial: 'K',
    verification: 'pending', invite_code: code, invited_by: ids.jordan, created_at: serverTimestamp(), ...overrides,
  };
}

// Dana's profile and the invite redeemed together, as the app writes them.
function joinBatch(db, { profileFields = {}, redeem = true, createProfile = true } = {}) {
  const batch = writeBatch(db);
  if (createProfile) batch.set(doc(db, 'profiles', dana), communityProfile(dana, profileFields));
  if (redeem) batch.update(doc(db, 'invites', code), { redeemed_by: dana, redeemed_at: serverTimestamp() });
  return batch;
}

// Linda, approved, and a Free listing of Marcus's shared with the community.
async function arrangeApprovedLinda() {
  await arrange(testEnv, async (db) => {
    await setDoc(doc(db, 'profiles', linda), communityProfile(linda, { first_name: 'Linda', verification: 'community', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'listings', shared), listing({ id: shared, visibility: 'campus_plus_community', created_at: Timestamp.now() }));
  });
}

describe('inviting', () => {
  test('a student invites two people a month, counted one at a time', async () => {
    await assertSucceeds(inviteBatch(jordan(), 'ABCDEFGH23').commit());
    await assertFails(inviteBatch(jordan(), 'ABCDEFGH24', { count: 1 }).commit());
    await assertSucceeds(inviteBatch(jordan(), 'ABCDEFGH24', { count: 2 }).commit());
    await assertFails(inviteBatch(jordan(), 'ABCDEFGH25', { count: 3 }).commit());
    await assertFails(inviteBatch(jordan(), 'ABCDEFGH25', { count: 1 }).commit());
  });

  test('a new month starts the count over', async () => {
    const lastMonth = new Date(Date.UTC(new Date().getUTCFullYear(), new Date().getUTCMonth() - 1, 1));
    await arrange(testEnv, (db) => setDoc(doc(db, 'invite_quotas', ids.jordan), {
      year: lastMonth.getUTCFullYear(), month: lastMonth.getUTCMonth() + 1, count: 2, last_invite_code: 'ABCDEFGH22',
    }));
    await assertFails(inviteBatch(jordan(), 'ABCDEFGH23', { count: 3 }).commit());
    await assertSucceeds(inviteBatch(jordan(), 'ABCDEFGH23', { count: 1 }).commit());
  });

  test('every invite counts against the quota', async () => {
    await assertFails(setDoc(doc(jordan(), 'invites', code), invite({ created_at: serverTimestamp() })));
    await assertFails(setDoc(doc(jordan(), 'invite_quotas', ids.jordan), { ...thisMonth(), count: 1, last_invite_code: code }));
    await assertFails(setDoc(doc(marcus(), 'invite_quotas', ids.jordan), { ...thisMonth(), count: 1, last_invite_code: code }));
    await assertFails(getDoc(doc(marcus(), 'invite_quotas', ids.jordan)));
  });

  test('an invite carries the student\'s own name and campus, and a code without look-alike characters', async () => {
    await assertFails(inviteBatch(jordan(), code, { fields: { inviter_name: 'Marcus Q.' } }).commit());
    await assertFails(inviteBatch(jordan(), code, { fields: { campus_id: ids.southport } }).commit());
    await assertFails(inviteBatch(jordan(), code, { fields: { inviter_id: ids.marcus } }).commit());
    await assertFails(inviteBatch(jordan(), 'ABCDEFGHI1').commit());
    await assertFails(inviteBatch(jordan(), code, { fields: { note: 'Hi' } }).commit());
  });

  test('community members cannot invite', async () => {
    await arrangeApprovedLinda();
    const db = asLinda();
    const batch = writeBatch(db);
    batch.set(doc(db, 'invites', code), invite({ inviter_id: linda, inviter_name: 'Linda K.', created_at: serverTimestamp() }));
    batch.set(doc(db, 'invite_quotas', linda), { ...thisMonth(), count: 1, last_invite_code: code });
    await assertFails(batch.commit());
  });

  test('anyone looks up an invite by its code, but only the inviter lists theirs', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'invites', code), invite()));
    await assertSucceeds(getDoc(doc(testEnv.unauthenticatedContext().firestore(), 'invites', code)));
    await assertFails(getDocs(collection(testEnv.unauthenticatedContext().firestore(), 'invites')));
    await assertSucceeds(getDocs(query(collection(jordan(), 'invites'), where('inviter_id', '==', ids.jordan))));
    await assertFails(getDocs(query(collection(marcus(), 'invites'), where('inviter_id', '==', ids.jordan))));
  });

  test('the inviter revokes an invite nobody used', async () => {
    await arrange(testEnv, async (db) => {
      await setDoc(doc(db, 'invites', code), invite());
      await setDoc(doc(db, 'invites', 'ABCDEFGH24'), invite({ redeemed_by: dana, redeemed_at: Timestamp.now() }));
    });
    await assertFails(deleteDoc(doc(marcus(), 'invites', code)));
    await assertSucceeds(deleteDoc(doc(jordan(), 'invites', code)));
    await assertFails(deleteDoc(doc(jordan(), 'invites', 'ABCDEFGH24')));
  });
});

describe('joining', () => {
  beforeEach(async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'invites', code), invite()));
  });

  test('a member joins by redeeming an invite with their profile, then waits for approval', async () => {
    await assertSucceeds(joinBatch(asDana()).commit());
    await assertFails(joinBatch(signedIn(testEnv, 'user-eli', 'eli@example.com')).commit());
  });

  test('the profile and the redeemed invite go together', async () => {
    await assertFails(joinBatch(asDana(), { redeem: false }).commit());
    await assertFails(joinBatch(asDana(), { createProfile: false }).commit());
  });

  test('joining needs a confirmed email and leaves approval to a moderator', async () => {
    await assertFails(joinBatch(asDana({ emailVerified: false })).commit());
    await assertFails(joinBatch(asDana(), { profileFields: { verification: 'community' } }).commit());
    await assertFails(joinBatch(asDana(), { profileFields: { role: 'student', verification: 'student' } }).commit());
  });

  test('campus and inviter come from the invite', async () => {
    await assertFails(joinBatch(asDana(), { profileFields: { campus_id: ids.southport } }).commit());
    await assertFails(joinBatch(asDana(), { profileFields: { invited_by: ids.marcus } }).commit());
  });

  test('an expired invite cannot be used', async () => {
    const fifteenDaysAgo = Timestamp.fromMillis(Date.now() - 15 * 86_400_000);
    await arrange(testEnv, (db) => setDoc(doc(db, 'invites', code), invite({ created_at: fifteenDaysAgo })));
    await assertFails(joinBatch(asDana()).commit());
  });

  test('a member cannot approve themselves', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'profiles', dana), communityProfile(dana, { created_at: Timestamp.now() })));
    await assertFails(updateDoc(doc(asDana(), 'profiles', dana), { verification: 'community' }));
  });
});

describe('approved community members', () => {
  beforeEach(arrangeApprovedLinda);

  test('see only listings shared with the community, even by ID', async () => {
    await assertSucceeds(getDoc(doc(asLinda(), 'listings', shared)));
    await assertFails(getDoc(doc(asLinda(), 'listings', ids.fridge)));
    const listings = collection(asLinda(), 'listings');
    await assertSucceeds(getDocs(query(listings, where('campus_id', '==', ids.northlake), where('status', '==', 'active'),
      where('visibility', '==', 'campus_plus_community'))));
    await assertFails(getDocs(query(listings, where('campus_id', '==', ids.northlake), where('status', '==', 'active'))));
  });

  test('offer cash on shared listings, never items, and nothing on campus-only ones', async () => {
    await assertSucceeds(setDoc(doc(asLinda(), 'offers', 'offer-linda'), offer({ id: 'offer-linda', listing_id: shared, bidder_id: linda })));
    await assertFails(setDoc(doc(asLinda(), 'offers', 'offer-items'), offer({ id: 'offer-items', listing_id: shared, bidder_id: linda, cash_dollars: 0, item_ids: [ids.lamp] })));
    await assertFails(setDoc(doc(asLinda(), 'offers', 'offer-fridge'), offer({ id: 'offer-fridge', bidder_id: linda })));
  });

  test('never list', async () => {
    await assertFails(setDoc(doc(asLinda(), 'listings', 'listing-linda'), freeListing({ id: 'listing-linda', owner_id: linda, visibility: 'campus_plus_community' })));
  });
});

describe('members waiting for approval', () => {
  test('read nothing but their own profile', async () => {
    await arrangeApprovedLinda();
    await arrange(testEnv, (db) => setDoc(doc(db, 'profiles', dana), communityProfile(dana, { created_at: Timestamp.now() })));
    await assertSucceeds(getDoc(doc(asDana(), 'profiles', dana)));
    await assertFails(getDoc(doc(asDana(), 'profiles', ids.jordan)));
    await assertFails(getDoc(doc(asDana(), 'listings', shared)));
  });
});

describe('students sharing with the community', () => {
  test('share a listing when they create it or later', async () => {
    await assertSucceeds(setDoc(doc(jordan(), 'listings', 'listing-new'), freeListing({ id: 'listing-new', visibility: 'campus_plus_community' })));
    await assertSucceeds(updateDoc(doc(jordan(), 'listings', ids.fridge), { visibility: 'campus_plus_community' }));
    await assertFails(updateDoc(doc(jordan(), 'listings', ids.fridge), { visibility: 'everyone' }));
    await assertFails(updateDoc(doc(marcus(), 'listings', ids.fridge), { visibility: 'campus_plus_community' }));
  });
});
