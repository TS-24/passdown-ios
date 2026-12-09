// Completed exchanges, which profiles count. Offers are private to their two parties, so Passed Down
// also writes this campus-readable record of who traded with whom.
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, doc, getDocs, query, serverTimestamp, setDoc, where, writeBatch } from 'firebase/firestore';
import { arrange, daysFromNow, ids, seed, setUpEnvironment, signedIn } from './fixtures.js';

let testEnv;
before(async () => { testEnv = await setUpEnvironment(); });
after(async () => { await testEnv.cleanup(); });
beforeEach(async () => { await seed(testEnv); });

const jordan = () => signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
const marcus = () => signedIn(testEnv, ids.marcus, 'marcus@northlake.edu');
const sam = () => signedIn(testEnv, ids.sam, 'sam@northlake.edu');
const sky = () => signedIn(testEnv, ids.sky, 'sky@southport.edu');

function exchange(overrides = {}) {
  return {
    id: ids.deskTrade, offer_id: ids.deskTrade, listing_id: ids.desk, seller_id: ids.jordan, bidder_id: ids.marcus,
    campus_id: ids.northlake, created_at: serverTimestamp(), ...overrides,
  };
}

// Jordan marks the desk Passed Down: the desk, the ottoman traded for it, the chat, and the record.
function passDownDesk(db, { skip = [], record = exchange() } = {}) {
  const batch = writeBatch(db);
  if (!skip.includes('desk')) batch.update(doc(db, 'listings', ids.desk), { status: 'passed_down' });
  batch.update(doc(db, 'listings', ids.ottoman), { status: 'passed_down' });
  batch.update(doc(db, 'chats', ids.deskTrade), { read_only_after: daysFromNow(7) });
  batch.set(doc(db, 'exchanges', ids.deskTrade), record);
  return batch;
}

describe('recording an exchange', () => {
  test('the seller records it with Passed Down', async () => {
    await assertSucceeds(passDownDesk(jordan()).commit());
  });

  test('not before the listing is passed down', async () => {
    await assertFails(setDoc(doc(jordan(), 'exchanges', ids.deskTrade), exchange()));
  });

  test('only the seller, with the offer\'s own parties and campus', async () => {
    await assertFails(passDownDesk(marcus(), { record: exchange() }).commit());
    await assertFails(passDownDesk(jordan(), { record: exchange({ bidder_id: ids.sam }) }).commit());
    await assertFails(passDownDesk(jordan(), { record: exchange({ campus_id: ids.southport }) }).commit());
    await assertFails(passDownDesk(jordan(), { record: exchange({ extra: true }) }).commit());
  });
});

describe('reading exchanges', () => {
  beforeEach(async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'exchanges', ids.deskTrade), exchange({ created_at: new Date() })));
  });

  test('campus-mates count someone\'s exchanges', async () => {
    await assertSucceeds(getDocs(query(collection(sam(), 'exchanges'),
      where('campus_id', '==', ids.northlake), where('bidder_id', '==', ids.marcus))));
  });

  test('another campus cannot', async () => {
    await assertFails(getDocs(query(collection(sky(), 'exchanges'),
      where('campus_id', '==', ids.northlake), where('bidder_id', '==', ids.marcus))));
  });
});
