// Listing photos are JPEG bytes in Firestore documents, because Cloud Storage needs the paid plan.
// A photo is uploaded before its listing exists, so only its owner reads it until the listing does.
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { deleteDoc, doc, getDoc, setDoc, updateDoc } from 'firebase/firestore';
import { ids, jpegBytes, photo, seed, setUpEnvironment, signedIn } from './fixtures.js';

let testEnv;
before(async () => { testEnv = await setUpEnvironment(); });
after(async () => { await testEnv.cleanup(); });
beforeEach(async () => { await seed(testEnv); });

const jordan = () => signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
const marcus = () => signedIn(testEnv, ids.marcus, 'marcus@northlake.edu');
const sky = () => signedIn(testEnv, ids.sky, 'sky@southport.edu');
// Each attempt gets its own ID: a second write to the same ID would be an update, not a create.
let photoCount = 0;
const uploadAsJordan = (fields) => setDoc(doc(jordan(), 'photos', `photo-new-${++photoCount}`), photo(fields));

describe('uploading a photo', () => {
  test('the owner uploads a photo before the listing exists', async () => {
    await assertSucceeds(uploadAsJordan({ listing_id: 'listing-new' }));
  });

  test('nobody uploads a photo as someone else', async () => {
    await assertFails(uploadAsJordan({ owner_id: ids.marcus }));
  });

  test('a photo is bytes, at most 1,000,000 of them', async () => {
    await assertSucceeds(uploadAsJordan({ data: jpegBytes(1_000_000) }));
    await assertFails(uploadAsJordan({ data: jpegBytes(1_000_001) }));
    await assertFails(uploadAsJordan({ data: 'not bytes' }));
  });

  test('unknown fields are rejected', async () => {
    await assertFails(uploadAsJordan({ caption: 'Cold' }));
  });

  test('photos cannot be changed', async () => {
    await assertFails(updateDoc(doc(jordan(), 'photos', ids.fridgePhoto), { data: jpegBytes(10) }));
  });
});

describe('deleting photos', () => {
  test('only the owner deletes a photo', async () => {
    await assertFails(deleteDoc(doc(marcus(), 'photos', ids.draftPhoto)));
    await assertSucceeds(deleteDoc(doc(jordan(), 'photos', ids.draftPhoto)));
  });

  test('deleting a photo that is already gone is not an error', async () => {
    await assertSucceeds(deleteDoc(doc(jordan(), 'photos', 'photo-never-uploaded')));
  });
});

describe('reading photos', () => {
  test('students see photos of active listings on their campus', async () => {
    await assertSucceeds(getDoc(doc(marcus(), 'photos', ids.fridgePhoto)));
    await assertFails(getDoc(doc(sky(), 'photos', ids.fridgePhoto)));
  });

  test('photos follow their listing: reserved ones stay visible, withdrawn ones only to the owner', async () => {
    await assertSucceeds(getDoc(doc(marcus(), 'photos', ids.deskPhoto)));
    await assertFails(getDoc(doc(marcus(), 'photos', ids.bikePhoto)));
    await assertSucceeds(getDoc(doc(jordan(), 'photos', ids.bikePhoto)));
  });

  test('only the owner sees a photo whose listing is not published yet', async () => {
    await assertSucceeds(getDoc(doc(jordan(), 'photos', ids.draftPhoto)));
    await assertFails(getDoc(doc(marcus(), 'photos', ids.draftPhoto)));
  });
});
