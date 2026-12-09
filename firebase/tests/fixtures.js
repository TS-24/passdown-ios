import { readFileSync } from 'node:fs';
import { initializeTestEnvironment } from '@firebase/rules-unit-testing';
import { Bytes, doc, serverTimestamp, setDoc, Timestamp } from 'firebase/firestore';

export const ids = {
  northlake: 'campus-northlake',
  southport: 'campus-southport',
  quad: 'area-quad',
  lakefront: 'area-lakefront',
  jordan: 'user-jordan',
  marcus: 'user-marcus',
  sky: 'user-sky',
  fridge: 'listing-fridge',
  desk: 'listing-desk',
  fridgePhoto: 'photo-fridge',
  deskPhoto: 'photo-desk',
  draftPhoto: 'photo-draft',
};

export function setUpEnvironment() {
  return initializeTestEnvironment({
    projectId: process.env.GCLOUD_PROJECT ?? 'demo-passdown',
    firestore: { rules: readFileSync(new URL('../firestore.rules', import.meta.url), 'utf8') },
  });
}

// Northlake (Jordan and Marcus) and Southport (Sky), each with one pickup area, plus Jordan's
// active fridge and reserved desk, a photo of each, and a photo for a listing not published yet.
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
    await setDoc(doc(db, 'profiles', ids.sky), profile(ids.sky, ids.southport, { first_name: 'Sky', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'listings', ids.fridge), listing({ id: ids.fridge, created_at: Timestamp.now() }));
    await setDoc(doc(db, 'listings', ids.desk), listing({ id: ids.desk, title: 'Desk', status: 'reserved', created_at: Timestamp.now() }));
    await setDoc(doc(db, 'photos', ids.fridgePhoto), photo({ listing_id: ids.fridge, created_at: Timestamp.now() }));
    await setDoc(doc(db, 'photos', ids.deskPhoto), photo({ listing_id: ids.desk, created_at: Timestamp.now() }));
    await setDoc(doc(db, 'photos', ids.draftPhoto), photo({ listing_id: 'listing-new', created_at: Timestamp.now() }));
  });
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
