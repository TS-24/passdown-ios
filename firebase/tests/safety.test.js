// Ratings, reports, and blocks from the plan's Phase 8. Rules can't filter queries, so lists drop
// blocked people on device; reading one of their documents by ID is denied here.
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp, setDoc, updateDoc, where } from 'firebase/firestore';
import { arrange, ids, seed, setUpEnvironment, signedIn } from './fixtures.js';

let testEnv;
before(async () => { testEnv = await setUpEnvironment(); });
after(async () => { await testEnv.cleanup(); });
beforeEach(async () => { await seed(testEnv); });

const jordan = () => signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
const marcus = () => signedIn(testEnv, ids.marcus, 'marcus@northlake.edu');
const sam = () => signedIn(testEnv, ids.sam, 'sam@northlake.edu');
const sky = () => signedIn(testEnv, ids.sky, 'sky@southport.edu');

const passDownDesk = () => arrange(testEnv, async (db) => {
  await updateDoc(doc(db, 'listings', ids.desk), { status: 'passed_down' });
  await updateDoc(doc(db, 'listings', ids.ottoman), { status: 'passed_down' });
});

// Jordan rates Marcus for the desk-for-ottoman trade.
function rating(overrides = {}) {
  return {
    offer_id: ids.deskTrade,
    rater_id: ids.jordan,
    ratee_id: ids.marcus,
    campus_id: ids.northlake,
    stars: 5,
    feedback: 'On time and friendly.',
    created_at: serverTimestamp(),
    ...overrides,
  };
}

const rateAsJordan = (fields, ratingID = `${ids.deskTrade}_${ids.jordan}`) => setDoc(doc(jordan(), 'ratings', ratingID), rating(fields));

describe('ratings', () => {
  test('ratings only after Passed Down', async () => {
    await assertFails(rateAsJordan());
    await passDownDesk();
    await assertSucceeds(rateAsJordan());
    const marcusRating = rating({ rater_id: ids.marcus, ratee_id: ids.jordan });
    await assertSucceeds(setDoc(doc(marcus(), 'ratings', `${ids.deskTrade}_${ids.marcus}`), marcusRating));
  });

  test('one rating per party per exchange', async () => {
    await passDownDesk();
    await assertSucceeds(rateAsJordan());
    await assertFails(rateAsJordan({ stars: 1 }));
  });

  test('a rating is filed under its exchange and rater', async () => {
    await passDownDesk();
    await assertFails(rateAsJordan({}, 'rating-new'));
  });

  test('only participants rate, and only each other', async () => {
    await passDownDesk();
    await assertFails(setDoc(doc(sam(), 'ratings', `${ids.deskTrade}_${ids.sam}`), rating({ rater_id: ids.sam })));
    await assertFails(rateAsJordan({ ratee_id: ids.jordan }));
    await assertFails(rateAsJordan({ ratee_id: ids.sam }));
  });

  test('stars run 1 to 5, feedback up to 280 characters', async () => {
    await passDownDesk();
    await assertFails(rateAsJordan({ stars: 0 }));
    await assertFails(rateAsJordan({ stars: 6 }));
    await assertFails(rateAsJordan({ feedback: 'x'.repeat(281) }));
  });

  test('students on the same campus read ratings', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'ratings', `${ids.deskTrade}_${ids.jordan}`), rating()));
    await assertSucceeds(getDocs(query(collection(sam(), 'ratings'), where('campus_id', '==', ids.northlake), where('ratee_id', '==', ids.marcus))));
    await assertFails(getDoc(doc(sky(), 'ratings', `${ids.deskTrade}_${ids.jordan}`)));
  });
});

function report(overrides = {}) {
  return {
    reporter_id: ids.sam,
    target_user_id: ids.marcus,
    listing_id: ids.lamp,
    chat_id: null,
    reason: 'suspected_scam',
    details: 'Asked for payment up front.',
    created_at: serverTimestamp(),
    ...overrides,
  };
}

const reportAsSam = (fields) => setDoc(doc(sam(), 'reports', 'report-new'), report(fields));

describe('reports', () => {
  test('anyone signed in files a report, nobody reads one', async () => {
    await assertSucceeds(reportAsSam());
    await arrange(testEnv, (db) => setDoc(doc(db, 'reports', 'report-1'), report()));
    await assertFails(getDoc(doc(sam(), 'reports', 'report-1')));
  });

  test('reports are filed as yourself, about someone else, for a listed reason', async () => {
    await assertFails(reportAsSam({ reporter_id: ids.jordan }));
    await assertFails(reportAsSam({ target_user_id: ids.sam }));
    await assertFails(reportAsSam({ reason: 'bored' }));
    await assertFails(reportAsSam({ details: 'x'.repeat(2001) }));
  });
});

function block(overrides = {}) {
  return { blocker_id: ids.marcus, blocked_id: ids.jordan, created_at: serverTimestamp(), ...overrides };
}

const blockAsMarcus = (fields, blockID = `${ids.marcus}_${ids.jordan}`) => setDoc(doc(marcus(), 'blocks', blockID), block(fields));

describe('blocks', () => {
  test('a student blocks someone', async () => {
    await assertSucceeds(blockAsMarcus());
  });

  test('a block is filed under blocker and blocked, as yourself, about someone else', async () => {
    await assertFails(blockAsMarcus({}, 'block-new'));
    await assertFails(blockAsMarcus({ blocker_id: ids.sam }, `${ids.sam}_${ids.jordan}`));
    await assertFails(blockAsMarcus({ blocked_id: ids.marcus }, `${ids.marcus}_${ids.marcus}`));
  });

  test('both people read the block, so each app can hide the other', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'blocks', `${ids.marcus}_${ids.jordan}`), block()));
    await assertSucceeds(getDocs(query(collection(marcus(), 'blocks'), where('blocker_id', '==', ids.marcus))));
    await assertSucceeds(getDocs(query(collection(jordan(), 'blocks'), where('blocked_id', '==', ids.jordan))));
    await assertFails(getDoc(doc(sam(), 'blocks', `${ids.marcus}_${ids.jordan}`)));
  });

  // Jordan blocked Marcus: neither reads the other's listing, their offer, or their chat and what's in it.
  test('a block hides everything both ways', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'blocks', `${ids.jordan}_${ids.marcus}`), block({ blocker_id: ids.jordan, blocked_id: ids.marcus })));
    for (const [db, theirListing] of [[marcus(), ids.fridge], [jordan(), ids.lamp]]) {
      await assertFails(getDoc(doc(db, 'listings', theirListing)));
      await assertFails(getDoc(doc(db, 'offers', ids.marcusBid)));
      await assertFails(getDoc(doc(db, 'chats', ids.deskTrade)));
      await assertFails(getDocs(collection(db, 'chats', ids.deskTrade, 'messages')));
      await assertFails(getDocs(collection(db, 'chats', ids.deskTrade, 'meetups')));
    }
  });

  test('blocked users cannot send messages', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'blocks', `${ids.marcus}_${ids.jordan}`), block()));
    const message = (sender) => ({ id: 'message-new', chat_id: ids.deskTrade, sender_id: sender, body: 'Hello?', created_at: serverTimestamp() });
    await assertFails(setDoc(doc(jordan(), 'chats', ids.deskTrade, 'messages', 'message-new'), message(ids.jordan)));
    await assertFails(setDoc(doc(marcus(), 'chats', ids.deskTrade, 'messages', 'message-new'), message(ids.marcus)));
  });

  test('blocks cannot be changed or deleted', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'blocks', `${ids.marcus}_${ids.jordan}`), block()));
    await assertFails(updateDoc(doc(marcus(), 'blocks', `${ids.marcus}_${ids.jordan}`), { blocked_id: ids.sam }));
    await assertFails(deleteDoc(doc(marcus(), 'blocks', `${ids.marcus}_${ids.jordan}`)));
  });
});
