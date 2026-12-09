import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { Bytes, doc, serverTimestamp, setDoc, Timestamp, writeBatch } from 'firebase/firestore';

export const ids = {
  northlake: 'campus-northlake',
  southport: 'campus-southport',
  quad: 'area-quad',
  lakefront: 'area-lakefront',
  jordan: 'user-jordan',
  marcus: 'user-marcus',
  sam: 'user-sam',
  sky: 'user-sky',
  fridge: 'listing-fridge',
  desk: 'listing-desk',
  ottoman: 'listing-ottoman',
  lamp: 'listing-lamp',
  rug: 'listing-rug',
  bike: 'listing-bike',
  fridgePhoto: 'photo-fridge',
  deskPhoto: 'photo-desk',
  bikePhoto: 'photo-bike',
  draftPhoto: 'photo-draft',
  deskTrade: 'offer-desk-trade',
  marcusBid: 'offer-marcus-bid',
  samRug: 'offer-sam-rug',
  union: 'spot-union',
  pier: 'spot-pier',
};

export function setUpEnvironment() {
  return initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT ?? 'demo-passdown',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
}

// Northlake (Jordan, Marcus, Sam) and Southport (Sky), each with one pickup area and one meetup
// spot. Jordan has an active fridge, a withdrawn bike, and a desk reserved by accepting Marcus's
// ottoman in trade (with its chat). Marcus bid cash on the fridge and Sam offered his rug for it.
// Marcus's lamp and Sam's rug are active. Photos of the fridge, desk, and bike, plus one for a
// listing not published yet.
export async function seed(testEnv) {
  await testEnv.clearFirestore();
  await testEnv.withSecurityRulesDisabled(async (context) => {
    const db = context.firestore();
    await setDoc(doc(db, 'campuses', ids.northlake), campus('Northlake University', ['northlake.edu']));
    await setDoc(doc(db, 'campuses', ids.northlake, 'areas', ids.quad), { id: ids.quad, name: 'Main Quad', lat: 42.05, lng: -87.67 });
    await setDoc(doc(db, 'campuses', ids.southport), campus('Southport College', ['southport.edu']));
    await setDoc(doc(db, 'campuses', ids.southport, 'areas', ids.lakefront), { id: ids.lakefront, name: 'Lakefront', lat: 41.88, lng: -87.62 });
    await setDoc(doc(db, 'profiles', ids.jordan), profile(ids.jordan, ids.northlake, { first_name: 'Jordan', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'profiles', ids.marcus), profile(ids.marcus, ids.northlake, { first_name: 'Marcus', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'profiles', ids.sam), profile(ids.sam, ids.northlake, { first_name: 'Sam', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'profiles', ids.sky), profile(ids.sky, ids.southport, { first_name: 'Sky', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'campuses', ids.northlake, 'meetup_spots', ids.union), { name: 'Student Union lobby', lat: 42.05, lng: -87.67, note: 'Open until 10 PM' });
    await setDoc(doc(db, 'campuses', ids.southport, 'meetup_spots', ids.pier), { name: 'Pier entrance', lat: 41.88, lng: -87.62, note: 'Busy until 9 PM' });
    await setDoc(doc(db, 'listings', ids.fridge), listing({ id: ids.fridge, created_at: Timestamp.now() }));
    await setDoc(doc(db, 'listings', ids.desk), listing({ id: ids.desk, title: 'Desk', status: 'reserved', accepted_offer_id: ids.deskTrade, created_at: Timestamp.now() }));
    await setDoc(doc(db, 'listings', ids.bike), freeListing({ id: ids.bike, title: 'Bike', status: 'withdrawn', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'listings', ids.ottoman), freeListing({ id: ids.ottoman, owner_id: ids.marcus, title: 'Ottoman', status: 'reserved', accepted_offer_id: ids.deskTrade, created_at: Timestamp.now() }));
    await setDoc(doc(db, 'listings', ids.lamp), freeListing({ id: ids.lamp, owner_id: ids.marcus, title: 'Lamp', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'listings', ids.rug), freeListing({ id: ids.rug, owner_id: ids.sam, title: 'Rug', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'offers', ids.deskTrade), offer({ id: ids.deskTrade, listing_id: ids.desk, kind: 'offer', cash_dollars: 0, item_ids: [ids.ottoman], status: 'accepted', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'offers', ids.marcusBid), offer({ id: ids.marcusBid, created_at: Timestamp.now() }));
    await setDoc(doc(db, 'offers', ids.samRug), offer({ id: ids.samRug, bidder_id: ids.sam, cash_dollars: 0, item_ids: [ids.rug], created_at: Timestamp.now() }));
    await setDoc(doc(db, 'chats', ids.deskTrade), chat({ id: ids.deskTrade, offer_id: ids.deskTrade, listing_id: ids.desk, updated_at: Timestamp.now() }));
    await setDoc(doc(db, 'photos', ids.fridgePhoto), photo({ listing_id: ids.fridge, created_at: Timestamp.now() }));
    await setDoc(doc(db, 'photos', ids.deskPhoto), photo({ listing_id: ids.desk, created_at: Timestamp.now() }));
    await setDoc(doc(db, 'photos', ids.bikePhoto), photo({ listing_id: ids.bike, created_at: Timestamp.now() }));
    await setDoc(doc(db, 'photos', ids.draftPhoto), photo({ listing_id: 'listing-new', created_at: Timestamp.now() }));
  });
}

// Writes as an admin, for arranging a test's starting state.
export function arrange(testEnv, write) {
  return testEnv.withSecurityRulesDisabled((context) => write(context.firestore()));
}

// A signed-in user whose email Firebase has verified, unless `emailVerified` says otherwise.
export function signedIn(testEnv, uid, email, { emailVerified = true } = {}) {
  return testEnv.authenticatedContext(uid, { email, email_verified: emailVerified }).firestore();
}

export function profile(uid, campusID, overrides = {}) {
  return {
    id: uid,
    campus_id: campusID,
    role: 'student',
    first_name: 'Tess',
    last_initial: 'Q',
    class_year: 2027,
    verification: 'student',
    created_at: serverTimestamp(),
    ...overrides,
  };
}

// Jordan's fridge, valid as written: Sell, Trade, and Bid with a price and a bid deadline.
export function listing(overrides = {}) {
  return {
    id: 'listing-new',
    owner_id: ids.jordan,
    campus_id: ids.northlake,
    title: 'Mini fridge',
    description: 'Cold.',
    category: 'appliances',
    condition: 'good',
    options: ['sell', 'trade', 'bid'],
    price_dollars: 30,
    bid_deadline: daysFromNow(6),
    available_until: daysFromNow(7),
    pickup_area_id: ids.quad,
    visibility: 'campus_only',
    status: 'active',
    created_at: serverTimestamp(),
    ...overrides,
  };
}

// Jordan's Free listing: no price or bid deadline.
export function freeListing(overrides = {}) {
  const { price_dollars, bid_deadline, ...free } = listing({ options: ['free'] });
  return { ...free, ...overrides };
}

// Marcus's $25 cash bid on Jordan's fridge, valid as written.
export function offer(overrides = {}) {
  return {
    id: 'offer-new',
    listing_id: ids.fridge,
    seller_id: ids.jordan,
    bidder_id: ids.marcus,
    campus_id: ids.northlake,
    kind: 'offer',
    cash_dollars: 25,
    item_ids: [],
    note: '',
    status: 'pending',
    created_at: serverTimestamp(),
    ...overrides,
  };
}

// The chat Jordan opens by accepting Marcus's offer. The seller is listed first.
export function chat(overrides = {}) {
  return {
    id: 'offer-new',
    offer_id: 'offer-new',
    listing_id: ids.fridge,
    participant_ids: [ids.jordan, ids.marcus],
    updated_at: serverTimestamp(),
    ...overrides,
  };
}

// The seller's accept batch: the offer, its listing and items reserved, and the chat opened,
// minus whatever `skip` names ('listing', 'items', 'chat').
export function acceptBatch(db, { offerID, listingID, itemIDs = [], participantIDs, skip = [] }) {
  const batch = writeBatch(db);
  const reserve = { status: 'reserved', accepted_offer_id: offerID };
  batch.update(doc(db, 'offers', offerID), { status: 'accepted' });
  if (!skip.includes('listing')) batch.update(doc(db, 'listings', listingID), reserve);
  if (!skip.includes('items')) itemIDs.forEach((itemID) => batch.update(doc(db, 'listings', itemID), reserve));
  if (!skip.includes('chat')) {
    batch.set(doc(db, 'chats', offerID), chat({ id: offerID, offer_id: offerID, listing_id: listingID, participant_ids: participantIDs }));
  }
  return batch;
}

// A JPEG Jordan uploaded for the fridge.
export function photo(overrides = {}) {
  return {
    owner_id: ids.jordan,
    listing_id: ids.fridge,
    data: jpegBytes(1024),
    created_at: serverTimestamp(),
    ...overrides,
  };
}

export function jpegBytes(count) {
  return Bytes.fromUint8Array(new Uint8Array(count));
}

export function daysFromNow(days) {
  return Timestamp.fromMillis(Date.now() + days * 24 * 60 * 60 * 1000);
}

function campus(name, emailDomains) {
  return { name, email_domains: emailDomains, time_zone: 'America/Chicago', center_lat: 42.05, center_lng: -87.68 };
}
