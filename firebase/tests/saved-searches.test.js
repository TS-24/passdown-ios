// Saved searches belong to one student, who keeps their match count on device.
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

function savedSearch(overrides = {}) {
  return {
    user_id: ids.jordan,
    query: 'lamp',
    filters: { category: 'furniture', max_price: 20 },
    new_match_count: 0,
    created_at: serverTimestamp(),
    last_checked_at: serverTimestamp(),
    ...overrides,
  };
}

describe('saved searches', () => {
  test('only the owner reads and writes a saved search', async () => {
    await assertSucceeds(setDoc(doc(jordan(), 'saved_searches', 'search-new'), savedSearch()));
    await assertFails(setDoc(doc(marcus(), 'saved_searches', 'search-marcus'), savedSearch()));

    await arrange(testEnv, (db) => setDoc(doc(db, 'saved_searches', 'search-1'), savedSearch()));
    await assertSucceeds(getDocs(query(collection(jordan(), 'saved_searches'), where('user_id', '==', ids.jordan))));
    await assertSucceeds(updateDoc(doc(jordan(), 'saved_searches', 'search-1'), { new_match_count: 3 }));
    await assertFails(getDoc(doc(marcus(), 'saved_searches', 'search-1')));
    await assertFails(updateDoc(doc(marcus(), 'saved_searches', 'search-1'), { new_match_count: 0 }));
    await assertFails(deleteDoc(doc(marcus(), 'saved_searches', 'search-1')));
    await assertSucceeds(deleteDoc(doc(jordan(), 'saved_searches', 'search-1')));
  });

  test('a saved search cannot be handed to someone else', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'saved_searches', 'search-1'), savedSearch()));
    await assertFails(updateDoc(doc(jordan(), 'saved_searches', 'search-1'), { user_id: ids.marcus }));
  });

  test('a saved search keeps only its words, filters, and match count', async () => {
    await assertFails(setDoc(doc(jordan(), 'saved_searches', 's-extra'), savedSearch({ alerts: true })));
    await assertFails(setDoc(doc(jordan(), 'saved_searches', 's-category'), savedSearch({ filters: { category: 'cars' } })));
    await assertFails(setDoc(doc(jordan(), 'saved_searches', 's-price'), savedSearch({ filters: { max_price: -1 } })));
    await assertFails(setDoc(doc(jordan(), 'saved_searches', 's-filter'), savedSearch({ filters: { color: 'red' } })));
    await assertFails(setDoc(doc(jordan(), 'saved_searches', 's-count'), savedSearch({ new_match_count: 5 })));
    await assertSucceeds(setDoc(doc(jordan(), 'saved_searches', 's-words'), savedSearch({ filters: {} })));
  });

  test('only the match count and last check change after saving', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, 'saved_searches', 'search-1'), savedSearch()));
    await assertSucceeds(updateDoc(doc(jordan(), 'saved_searches', 'search-1'), { new_match_count: 2, last_checked_at: serverTimestamp() }));
    await assertFails(updateDoc(doc(jordan(), 'saved_searches', 'search-1'), { query: 'rug' }));
    await assertFails(updateDoc(doc(jordan(), 'saved_searches', 'search-1'), { new_match_count: -1 }));
  });
});
