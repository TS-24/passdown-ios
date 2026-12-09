// The listing field checks on create and edit, plus campus-scoped reads.
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, deleteField, doc, getDoc, getDocs, query, setDoc, updateDoc, where } from 'firebase/firestore';
import { daysFromNow, ids, listing, seed, setUpEnvironment, signedIn } from './fixtures.js';

let testEnv;
before(async () => { testEnv = await setUpEnvironment(); });
after(async () => { await testEnv.cleanup(); });
beforeEach(async () => { await seed(testEnv); });

const jordan = () => signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
const marcus = () => signedIn(testEnv, ids.marcus, 'marcus@northlake.edu');
const sky = () => signedIn(testEnv, ids.sky, 'sky@southport.edu');
const createAsJordan = (fields) => setDoc(doc(jordan(), 'listings', 'listing-new'), listing(fields));

describe('creating a listing', () => {
  test('a valid Sell, Trade, and Bid listing is created', async () => {
    await assertSucceeds(createAsJordan());
  });

  test('a Free listing needs no price or bid deadline', async () => {
    const { price_dollars, bid_deadline, ...free } = listing({ options: ['free'] });
    await assertSucceeds(setDoc(doc(jordan(), 'listings', 'listing-new'), free));
  });

  test('a listing starts active, campus only, on the owner\'s campus', async () => {
    await assertFails(createAsJordan({ status: 'reserved' }));
    await assertFails(createAsJordan({ visibility: 'campus_plus_community' }));
    await assertFails(createAsJordan({ campus_id: ids.southport }));
  });

  test('nobody creates a listing owned by someone else', async () => {
    await assertFails(createAsJordan({ owner_id: ids.marcus }));
  });

  test('Sell requires a price, and a price requires Sell', async () => {
    await assertFails(createAsJordan({ options: ['sell'], price_dollars: null, bid_deadline: null }));
    await assertFails(createAsJordan({ options: ['free'], price_dollars: 30, bid_deadline: null }));
    await assertFails(createAsJordan({ price_dollars: 0 }));
    await assertFails(createAsJordan({ price_dollars: 10001 }));
  });

  test('Bid requires a deadline before the listing ends', async () => {
    await assertFails(createAsJordan({ options: ['bid'], price_dollars: null, bid_deadline: null }));
    await assertFails(createAsJordan({ options: ['bid'], price_dollars: null, bid_deadline: daysFromNow(3), available_until: daysFromNow(2) }));
  });

  test('a listing has at least one option, each once, from the known four', async () => {
    await assertFails(createAsJordan({ options: [], price_dollars: null, bid_deadline: null }));
    await assertFails(createAsJordan({ options: ['free', 'free'], price_dollars: null, bid_deadline: null }));
    await assertFails(createAsJordan({ options: ['raffle'], price_dollars: null, bid_deadline: null }));
  });

  test('deadlines in the past are rejected', async () => {
    await assertFails(createAsJordan({ options: ['free'], price_dollars: null, bid_deadline: null, available_until: daysFromNow(-1 / 24) }));
    await assertFails(createAsJordan({ bid_deadline: daysFromNow(-1 / 24) }));
  });

  test('the pickup spot is on the owner\'s campus', async () => {
    await assertFails(createAsJordan({ pickup_area_id: ids.lakefront }));
  });

  test('titles, descriptions, categories, and conditions follow the old checks', async () => {
    await assertFails(createAsJordan({ title: '  ' }));
    await assertFails(createAsJordan({ title: 'x'.repeat(81) }));
    await assertFails(createAsJordan({ description: 'x'.repeat(1001) }));
    await assertFails(createAsJordan({ category: 'cars' }));
    await assertFails(createAsJordan({ condition: 'broken' }));
  });

  test('Clothing is a category', async () => {
    await assertSucceeds(createAsJordan({ category: 'clothing' }));
  });

  test('unknown fields are rejected', async () => {
    await assertFails(createAsJordan({ featured: true }));
  });

  test('a new listing has no accepted offer', async () => {
    await assertFails(createAsJordan({ accepted_offer_id: ids.marcusBid }));
  });

  test('a listing carries at most 20 photos', async () => {
    const photos = (count) => Array.from({ length: count }, (_, position) => ({ storage_path: `photos/photo-${position}`, position }));
    await assertSucceeds(createAsJordan({ listing_photos: photos(20) }));
    await assertFails(setDoc(doc(jordan(), 'listings', 'listing-new-2'), listing({ id: 'listing-new-2', listing_photos: photos(21) })));
  });
});

describe('reading listings', () => {
  test('students read active listings on their campus', async () => {
    await assertSucceeds(getDoc(doc(marcus(), 'listings', ids.fridge)));
  });

  test('students cannot read listings on another campus', async () => {
    await assertFails(getDoc(doc(sky(), 'listings', ids.fridge)));
  });

  // Bidders still see a listing once it's reserved, and profiles count what was passed down.
  test('students read reserved listings on their campus, but only the owner reads a withdrawn one', async () => {
    await assertSucceeds(getDoc(doc(marcus(), 'listings', ids.desk)));
    await assertFails(getDoc(doc(marcus(), 'listings', ids.bike)));
    await assertSucceeds(getDoc(doc(jordan(), 'listings', ids.bike)));
  });

  test('students list their campus\'s active listings', async () => {
    await assertSucceeds(getDocs(query(collection(marcus(), 'listings'), where('campus_id', '==', ids.northlake), where('status', '==', 'active'))));
  });
});

describe('editing listings', () => {
  test('the owner edits an active listing', async () => {
    await assertSucceeds(updateDoc(doc(jordan(), 'listings', ids.fridge), {
      title: 'Mini fridge (3.1 cu ft)',
      options: ['free'],
      price_dollars: deleteField(),
      bid_deadline: deleteField(),
    }));
  });

  test('the owner swaps the photo', async () => {
    await assertSucceeds(updateDoc(doc(jordan(), 'listings', ids.fridge), {
      listing_photos: [{ storage_path: `photos/${ids.draftPhoto}`, position: 0 }],
    }));
  });

  test('only the owner edits', async () => {
    await assertFails(updateDoc(doc(marcus(), 'listings', ids.fridge), { title: 'Hacked' }));
  });

  test('status, owner, and campus are not client-editable', async () => {
    await assertFails(updateDoc(doc(jordan(), 'listings', ids.fridge), { status: 'passed_down' }));
    await assertFails(updateDoc(doc(jordan(), 'listings', ids.fridge), { owner_id: ids.marcus }));
    await assertFails(updateDoc(doc(jordan(), 'listings', ids.fridge), { campus_id: ids.southport }));
  });

  test('a listing that is no longer active cannot be edited', async () => {
    await assertFails(updateDoc(doc(jordan(), 'listings', ids.desk), { title: 'Standing desk' }));
  });

  test('edits still follow the create checks', async () => {
    await assertFails(updateDoc(doc(jordan(), 'listings', ids.fridge), { price_dollars: deleteField() }));
    await assertFails(updateDoc(doc(jordan(), 'listings', ids.fridge), { available_until: daysFromNow(-1) }));
  });
});

describe('campuses', () => {
  test('signed-in students read campuses and their own campus\'s pickup spots', async () => {
    await assertSucceeds(getDoc(doc(jordan(), 'campuses', ids.southport)));
    await assertSucceeds(getDoc(doc(jordan(), 'campuses', ids.northlake, 'areas', ids.quad)));
    await assertFails(getDoc(doc(jordan(), 'campuses', ids.southport, 'areas', ids.lakefront)));
  });

  test('clients cannot write campuses or pickup spots', async () => {
    await assertFails(setDoc(doc(jordan(), 'campuses', 'campus-new'), { name: 'Fake U', email_domains: ['gmail.com'] }));
    await assertFails(setDoc(doc(jordan(), 'campuses', ids.northlake, 'areas', 'area-new'), { name: 'Roof' }));
  });

  // Sign-up checks the email's domain before an account exists.
  test('signed-out visitors find a campus by email domain but see no pickup spots', async () => {
    const db = testEnv.unauthenticatedContext().firestore();
    await assertSucceeds(getDocs(query(collection(db, 'campuses'), where('email_domains', 'array-contains-any', ['northlake.edu']))));
    await assertFails(getDoc(doc(db, 'campuses', ids.northlake, 'areas', ids.quad)));
  });
});
