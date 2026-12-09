// Chats from the plan's Phase 6 and meetups from Phase 8: participants only, read-only a week
// after Passed Down, and closed to people who blocked each other.
import { after, before, beforeEach, describe, test } from 'node:test';
import { assertFails, assertSucceeds } from '@firebase/rules-unit-testing';
import { collection, deleteDoc, doc, getDoc, getDocs, query, serverTimestamp, setDoc, updateDoc, where, writeBatch } from 'firebase/firestore';
import { acceptBatch, arrange, chat, daysFromNow, ids, seed, setUpEnvironment, signedIn } from './fixtures.js';

let testEnv;
before(async () => { testEnv = await setUpEnvironment(); });
after(async () => { await testEnv.cleanup(); });
beforeEach(async () => { await seed(testEnv); });

const jordan = () => signedIn(testEnv, ids.jordan, 'jordan@northlake.edu');
const marcus = () => signedIn(testEnv, ids.marcus, 'marcus@northlake.edu');
const sam = () => signedIn(testEnv, ids.sam, 'sam@northlake.edu');

const chatPath = ['chats', ids.deskTrade];

function message(overrides = {}) {
  return { id: 'message-new', chat_id: ids.deskTrade, sender_id: ids.marcus, body: 'Still free Friday?', created_at: serverTimestamp(), ...overrides };
}

function meetup(overrides = {}) {
  return { id: 'meetup-new', chat_id: ids.deskTrade, spot_id: ids.union, proposed_at: daysFromNow(1), proposed_by: ids.jordan, status: 'proposed', ...overrides };
}

const sendAsMarcus = (fields) => setDoc(doc(marcus(), ...chatPath, 'messages', 'message-new'), message(fields));
const proposeAsJordan = (fields) => setDoc(doc(jordan(), ...chatPath, 'meetups', 'meetup-new'), meetup(fields));
const blockJordanFromMarcus = () => arrange(testEnv, (db) => setDoc(doc(db, 'blocks', `${ids.marcus}_${ids.jordan}`), { blocker_id: ids.marcus, blocked_id: ids.jordan }));

// Jordan accepts Marcus's cash bid on the fridge.
const acceptMarcusBid = (db, { skip = [], participantIDs = [ids.jordan, ids.marcus] } = {}) => acceptBatch(db, {
  offerID: ids.marcusBid, listingID: ids.fridge, participantIDs, skip,
});

describe('opening and reading chats', () => {
  test('a chat opens with the accepted offer', async () => {
    await assertFails(setDoc(doc(jordan(), 'chats', ids.marcusBid), chat({ id: ids.marcusBid, offer_id: ids.marcusBid })));
    await assertFails(acceptMarcusBid(jordan(), { skip: ['chat'] }).commit());
    await assertFails(acceptMarcusBid(jordan(), { participantIDs: [ids.marcus, ids.jordan] }).commit());
    await assertSucceeds(acceptMarcusBid(jordan()).commit());
  });

  test('only participants read a chat', async () => {
    await assertSucceeds(getDoc(doc(marcus(), ...chatPath)));
    await assertFails(getDoc(doc(sam(), ...chatPath)));
  });

  test('participants list the chats they are in', async () => {
    await assertSucceeds(getDocs(query(collection(jordan(), 'chats'), where('participant_ids', 'array-contains', ids.jordan))));
  });
});

describe('messages', () => {
  test('a participant sends a message', async () => {
    await assertSucceeds(sendAsMarcus());
  });

  test('non-participants cannot send messages', async () => {
    await assertFails(setDoc(doc(sam(), ...chatPath, 'messages', 'message-new'), message({ sender_id: ids.sam })));
  });

  test('nobody sends as someone else', async () => {
    await assertFails(sendAsMarcus({ sender_id: ids.jordan }));
  });

  test('a message has 1 to 2,000 characters and no unknown fields', async () => {
    await assertFails(sendAsMarcus({ body: '   ' }));
    await assertFails(sendAsMarcus({ body: 'x'.repeat(2001) }));
    await assertFails(sendAsMarcus({ urgent: true }));
  });

  test('participants read messages, nobody else', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, ...chatPath, 'messages', 'message-1'), message({ id: 'message-1' })));
    await assertSucceeds(getDocs(collection(jordan(), ...chatPath, 'messages')));
    await assertFails(getDocs(collection(sam(), ...chatPath, 'messages')));
  });

  test('messages cannot be edited or deleted', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, ...chatPath, 'messages', 'message-1'), message({ id: 'message-1' })));
    await assertFails(updateDoc(doc(marcus(), ...chatPath, 'messages', 'message-1'), { body: 'Edited' }));
    await assertFails(deleteDoc(doc(marcus(), ...chatPath, 'messages', 'message-1')));
  });

  test('a read-only chat takes no new messages', async () => {
    await arrange(testEnv, (db) => updateDoc(doc(db, ...chatPath), { read_only_after: daysFromNow(-1) }));
    await assertFails(sendAsMarcus());
  });

  test('the sender updates the chat\'s last message preview', async () => {
    const preview = { sender_id: ids.marcus, body: 'Still free Friday?', created_at: serverTimestamp() };
    await assertSucceeds(updateDoc(doc(marcus(), ...chatPath), { last_message: preview, updated_at: serverTimestamp() }));
    await assertFails(updateDoc(doc(marcus(), ...chatPath), { last_message: { ...preview, sender_id: ids.jordan }, updated_at: serverTimestamp() }));
    await assertFails(updateDoc(doc(sam(), ...chatPath), { last_message: { ...preview, sender_id: ids.sam }, updated_at: serverTimestamp() }));
  });

  test('participants cannot rewrite who is in the chat', async () => {
    await assertFails(updateDoc(doc(jordan(), ...chatPath), { participant_ids: [ids.jordan, ids.sam] }));
  });
});

// Jordan marks the desk Passed Down: the desk, the ottoman traded for it, and the chat closing in a week.
function passDownDesk(db, { skip = [] } = {}) {
  const batch = writeBatch(db);
  batch.update(doc(db, 'listings', ids.desk), { status: 'passed_down' });
  if (!skip.includes('ottoman')) batch.update(doc(db, 'listings', ids.ottoman), { status: 'passed_down' });
  if (!skip.includes('chat')) batch.update(doc(db, ...chatPath), { read_only_after: daysFromNow(7) });
  return batch;
}

describe('marking Passed Down', () => {
  test('Passed Down closes the trade\'s items', async () => {
    await assertFails(passDownDesk(jordan(), { skip: ['ottoman'] }).commit());
    await assertSucceeds(passDownDesk(jordan()).commit());
  });

  test('only the seller marks it', async () => {
    await assertFails(passDownDesk(marcus()).commit());
  });

  test('Passed Down needs a reserved listing', async () => {
    await assertFails(updateDoc(doc(jordan(), 'listings', ids.fridge), { status: 'passed_down' }));
  });

  test('a chat goes read-only only once its listing is passed down', async () => {
    await assertFails(updateDoc(doc(jordan(), ...chatPath), { read_only_after: daysFromNow(7) }));
  });
});

describe('meetups', () => {
  test('a participant proposes a future time at a spot on their campus', async () => {
    await assertSucceeds(proposeAsJordan());
  });

  test('the time is ahead and the spot is on campus', async () => {
    await assertFails(proposeAsJordan({ proposed_at: daysFromNow(-1 / 24) }));
    await assertFails(proposeAsJordan({ spot_id: ids.pier }));
  });

  test('only participants propose, each as themselves', async () => {
    await assertFails(setDoc(doc(sam(), ...chatPath, 'meetups', 'meetup-new'), meetup({ proposed_by: ids.sam })));
    await assertFails(proposeAsJordan({ proposed_by: ids.marcus }));
  });

  test('a proposal starts as proposed', async () => {
    await assertFails(proposeAsJordan({ status: 'confirmed' }));
  });

  test('a block stops proposals', async () => {
    await blockJordanFromMarcus();
    await assertFails(proposeAsJordan());
  });

  test('the other participant confirms or declines, and nothing else changes', async () => {
    await arrange(testEnv, (db) => setDoc(doc(db, ...chatPath, 'meetups', 'meetup-1'), meetup({ id: 'meetup-1' })));
    await assertFails(updateDoc(doc(jordan(), ...chatPath, 'meetups', 'meetup-1'), { status: 'confirmed' }));
    await assertFails(updateDoc(doc(marcus(), ...chatPath, 'meetups', 'meetup-1'), { status: 'confirmed', proposed_at: daysFromNow(2) }));
    await assertSucceeds(updateDoc(doc(marcus(), ...chatPath, 'meetups', 'meetup-1'), { status: 'confirmed' }));
  });

  test('participants read meetups, nobody else', async () => {
    await assertSucceeds(getDocs(collection(marcus(), ...chatPath, 'meetups')));
    await assertFails(getDocs(collection(sam(), ...chatPath, 'meetups')));
  });
});

describe('meetup spots', () => {
  test('students read their own campus\'s spots only', async () => {
    await assertSucceeds(getDocs(collection(jordan(), 'campuses', ids.northlake, 'meetup_spots')));
    await assertFails(getDoc(doc(jordan(), 'campuses', ids.southport, 'meetup_spots', ids.pier)));
  });

  test('clients cannot write spots', async () => {
    await assertFails(setDoc(doc(jordan(), 'campuses', ids.northlake, 'meetup_spots', 'spot-new'), { name: 'Roof', lat: 0, lng: 0, note: '' }));
  });
});
