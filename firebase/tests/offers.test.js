// Submitting, declining, withdrawing, and accepting offers. With no server code on the free plan,
// accepting is one batch that the rules check as a whole with getAfter().
import assert from 'node:assert/strict';
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, doc, getDoc, getDocs, query, setDoc, updateDoc, where, writeBatch } from 'firebase/firestore';
import { acceptBatch, arrange, daysFromNow, freeListing, ids, listing, offer, seed, setUpEnvironment, signedIn } from './fixtures.js';

let testEnv;
before(async () => { testEnv = await setUpEnvironment(); });
after(async () => { await testEnv.cleanup(); });
beforeEach(async () => { await seed(testEnv); });

const jordan = () => signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
const marcus = () => signedIn(testEnv, ids.marcus, 'marcus@northlake.edu');
const sam = () => signedIn(testEnv, ids.sam, 'sam@northlake.edu');
const sky = () => signedIn(testEnv, ids.sky, 'sky@southport.edu');

// Each attempt gets its own ID: a second write to the same ID would be an update, not a create.
let offerCount = 0;
function offerAs(db, fields) {
  const id = `offer-new-${++offerCount}`;
  return setDoc(doc(db, 'offers', id), offer({ id, ...fields }));
}
const offerAsMarcus = (fields) => offerAs(marcus(), fields);

// Jordan's Trade-only chair and Bid-only TV whose bidding closed yesterday.
const arrangeChairAndTV = () => arrange(testEnv, async (db) => {
  const { price_dollars, bid_deadline, ...tradeOnly } = listing({ id: 'listing-chair', options: ['trade'] });
  await setDoc(doc(db, 'listings', 'listing-chair'), tradeOnly);
  await setDoc(doc(db, 'listings', 'listing-tv'), listing({ id: 'listing-tv', options: ['bid'], price_dollars: null, bid_deadline: daysFromNow(-1) }));
});

describe('submitting an offer', () => {
  test('a cash bid on an open Bid listing is created', async () => {
    await assertSucceeds(offerAsMarcus());
  });

  test('cash-only offers require Bid', async () => {
    await arrangeChairAndTV();
    await assertFails(offerAsMarcus({ listing_id: 'listing-chair' }));
  });

  test('Trade-only offers require an item', async () => {
    await arrangeChairAndTV();
    await assertFails(offerAsMarcus({ listing_id: 'listing-chair', cash_dollars: 5 }));
    await assertSucceeds(offerAsMarcus({ listing_id: 'listing-chair', cash_dollars: 5, item_ids: [ids.lamp] }));
  });

  test('claims require Free', async () => {
    const claim = { listing_id: ids.lamp, seller_id: ids.marcus, bidder_id: ids.jordan, kind: 'claim', cash_dollars: 0 };
    await assertSucceeds(offerAs(jordan(), claim));
    await assertFails(offerAs(jordan(), { ...claim, cash_dollars: 5 }));
    await assertFails(offerAsMarcus({ kind: 'claim', cash_dollars: 0 }));
  });

  test('a buy request offers exactly the asking price', async () => {
    await assertSucceeds(offerAsMarcus({ kind: 'buy', cash_dollars: 30 }));
    await assertFails(offerAsMarcus({ kind: 'buy', cash_dollars: 25 }));
  });

  test('nobody offers items they do not own', async () => {
    await assertSucceeds(offerAsMarcus({ cash_dollars: 0, item_ids: [ids.lamp] }));
    await assertFails(offerAsMarcus({ cash_dollars: 0, item_ids: [ids.rug] }));
  });

  test('offered items are active, each listed once', async () => {
    await assertFails(offerAsMarcus({ cash_dollars: 0, item_ids: [ids.ottoman] }));
    await assertFails(offerAsMarcus({ cash_dollars: 0, item_ids: [ids.lamp, ids.lamp] }));
  });

  test('an offer carries at most three items', async () => {
    await arrange(testEnv, async (db) => {
      for (const id of ['listing-m2', 'listing-m3', 'listing-m4']) {
        await setDoc(doc(db, 'listings', id), freeListing({ id, owner_id: ids.marcus }));
      }
    });
    await assertSucceeds(offerAsMarcus({ cash_dollars: 0, item_ids: [ids.lamp, 'listing-m2', 'listing-m3'] }));
    await assertFails(offerAsMarcus({ cash_dollars: 0, item_ids: [ids.lamp, 'listing-m2', 'listing-m3', 'listing-m4'] }));
  });

  test('nobody offers on their own listing', async () => {
    await assertFails(offerAs(jordan(), { bidder_id: ids.jordan }));
  });

  test('nobody offers as someone else', async () => {
    await assertFails(offerAsMarcus({ bidder_id: ids.sam }));
  });

  test('no offers after the bid deadline', async () => {
    await arrangeChairAndTV();
    await assertFails(offerAsMarcus({ listing_id: 'listing-tv' }));
  });

  test('seller and campus come from the listing', async () => {
    await assertFails(offerAsMarcus({ seller_id: ids.sam }));
    await assertFails(offerAsMarcus({ campus_id: ids.southport }));
  });

  test('students cannot offer on another campus\'s listing', async () => {
    await assertFails(offerAs(sky(), { bidder_id: ids.sky }));
  });

  test('an offer starts pending', async () => {
    await assertFails(offerAsMarcus({ status: 'accepted' }));
  });

  test('an empty offer is rejected', async () => {
    await assertFails(offerAsMarcus({ cash_dollars: 0 }));
  });

  test('a reserved listing takes no offers', async () => {
    await assertFails(offerAs(sam(), { listing_id: ids.desk, bidder_id: ids.sam }));
  });

  test('cash stays within $10,000 and notes within 280 characters', async () => {
    await assertFails(offerAsMarcus({ cash_dollars: 10001 }));
    await assertFails(offerAsMarcus({ note: 'x'.repeat(281) }));
  });

  test('unknown fields are rejected', async () => {
    await assertFails(offerAsMarcus({ featured: true }));
  });

  test('a block in either direction stops offers', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'blocks', `${ids.jordan}_${ids.marcus}`), { blocker_id: ids.jordan, blocked_id: ids.marcus }));
    await assertFails(offerAsMarcus());
    await arrange(testEnv, (db) => setDoc(doc(db, 'blocks', `${ids.sam}_${ids.jordan}`), { blocker_id: ids.sam, blocked_id: ids.jordan }));
    await assertFails(offerAs(sam(), { bidder_id: ids.sam }));
  });
});

describe('reading offers', () => {
  test('only the listing owner reads its offer board', async () => {
    await assertSucceeds(getDocs(query(collection(jordan(), 'offers'), where('seller_id', '==', ids.jordan), where('listing_id', '==', ids.fridge))));
    await assertFails(getDocs(query(collection(sam(), 'offers'), where('listing_id', '==', ids.fridge))));
    await assertFails(getDoc(doc(sam(), 'offers', ids.marcusBid)));
  });

  test('bidders read only their own offers', async () => {
    await assertSucceeds(getDoc(doc(marcus(), 'offers', ids.marcusBid)));
    await assertSucceeds(getDocs(query(collection(marcus(), 'offers'), where('bidder_id', '==', ids.marcus))));
    await assertFails(getDoc(doc(marcus(), 'offers', ids.samRug)));
  });
});

describe('declining and withdrawing an offer', () => {
  test('the seller declines and the bidder withdraws', async () => {
    await assertSucceeds(updateDoc(doc(jordan(), 'offers', ids.marcusBid), { status: 'declined' }));
    await assertSucceeds(updateDoc(doc(sam(), 'offers', ids.samRug), { status: 'withdrawn' }));
  });

  test('each side makes only its own moves', async () => {
    await assertFails(updateDoc(doc(marcus(), 'offers', ids.marcusBid), { status: 'declined' }));
    await assertFails(updateDoc(doc(jordan(), 'offers', ids.marcusBid), { status: 'withdrawn' }));
    await assertFails(updateDoc(doc(sam(), 'offers', ids.marcusBid), { status: 'withdrawn' }));
  });

  test('only a pending offer changes, and only its status', async () => {
    await assertFails(updateDoc(doc(jordan(), 'offers', ids.deskTrade), { status: 'declined' }));
    await assertFails(updateDoc(doc(marcus(), 'offers', ids.marcusBid), { cash_dollars: 30 }));
  });
});

const acceptSamsRug = (db, skip = []) => acceptBatch(db, {
  offerID: ids.samRug, listingID: ids.fridge, itemIDs: [ids.rug], participantIDs: [ids.jordan, ids.sam], skip,
});

describe('accepting an offer', () => {
  test('accepting reserves the listing and every offered item together', async () => {
    await assertFails(acceptSamsRug(jordan(), ['listing']).commit());
    await assertFails(acceptSamsRug(jordan(), ['items']).commit());
    await assertSucceeds(acceptSamsRug(jordan()).commit());
  });

  test('the seller closes the other offers in the same batch', async () => {
    const db = jordan();
    const batch = acceptSamsRug(db);
    batch.update(doc(db, 'offers', ids.marcusBid), { status: 'closed' });
    await assertSucceeds(batch.commit());
  });

  test('accepting with an unavailable item fails', async () => {
    await arrange(testEnv, (db) => updateDoc(doc(db, 'listings', ids.rug), { status: 'withdrawn' }));
    await assertFails(acceptSamsRug(jordan()).commit());
  });

  // Marcus offered his lamp to both Jordan and Sam, and both accept at once.
  test('two accepts sharing an item: only one succeeds', async () => {
    await arrange(testEnv, async (db) => {
      const { price_dollars, bid_deadline, ...chair } = listing({ id: 'listing-chair', owner_id: ids.sam, options: ['trade'] });
      await setDoc(doc(db, 'listings', 'listing-chair'), chair);
      await setDoc(doc(db, 'offers', 'offer-lamp-1'), offer({ id: 'offer-lamp-1', cash_dollars: 0, item_ids: [ids.lamp] }));
      await setDoc(doc(db, 'offers', 'offer-lamp-2'), offer({ id: 'offer-lamp-2', listing_id: 'listing-chair', seller_id: ids.sam, cash_dollars: 0, item_ids: [ids.lamp] }));
    });
    const results = await Promise.allSettled([
      acceptBatch(jordan(), { offerID: 'offer-lamp-1', listingID: ids.fridge, itemIDs: [ids.lamp], participantIDs: [ids.jordan, ids.marcus] }).commit(),
      acceptBatch(sam(), { offerID: 'offer-lamp-2', listingID: 'listing-chair', itemIDs: [ids.lamp], participantIDs: [ids.sam, ids.marcus] }).commit(),
    ]);
    assert.deepEqual(results.map((result) => result.status).sort(), ['fulfilled', 'rejected']);
    assert.equal(results.find((result) => result.status === 'rejected').reason.code, 'permission-denied');
  });

  test('a listing already reserved accepts nothing else', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'offers', 'offer-late'), offer({ id: 'offer-late', listing_id: ids.desk, bidder_id: ids.sam })));
    const late = acceptBatch(jordan(), { offerID: 'offer-late', listingID: ids.desk, participantIDs: [ids.jordan, ids.sam] });
    await assertFails(late.commit());
  });

  test('only the seller accepts', async () => {
    await assertFails(acceptSamsRug(sam()).commit());
  });

  test('accepting reserves nothing the offer does not include', async () => {
    const db = jordan();
    const batch = acceptSamsRug(db);
    batch.update(doc(db, 'listings', ids.lamp), { status: 'reserved', accepted_offer_id: ids.samRug });
    await assertFails(batch.commit());
  });
});

describe('withdrawing a listing', () => {
  test('the owner withdraws an active listing and closes its offers', async () => {
    const db = jordan();
    const batch = writeBatch(db);
    batch.update(doc(db, 'listings', ids.fridge), { status: 'withdrawn' });
    batch.update(doc(db, 'offers', ids.marcusBid), { status: 'closed' });
    batch.update(doc(db, 'offers', ids.samRug), { status: 'closed' });
    await assertSucceeds(batch.commit());
  });

  test('only the owner withdraws, and only an active listing', async () => {
    await assertFails(updateDoc(doc(marcus(), 'listings', ids.fridge), { status: 'withdrawn' }));
    await assertFails(updateDoc(doc(jordan(), 'listings', ids.desk), { status: 'withdrawn' }));
  });
});
