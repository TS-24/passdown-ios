// The emulator never checks indexes, so a query missing one passes every other test here and fails
// only in production.
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFileSync } from 'node:fs';

const { indexes } = JSON.parse(readFileSync(new URL('../firestore.indexes.json', import.meta.url), 'utf8'));

function hasIndex(collectionGroup, fieldPaths) {
  return indexes.some((index) => index.collectionGroup === collectionGroup
    && index.fields.map((field) => field.fieldPath).join() === fieldPaths.join());
}

// FirebasePublicProfileService averages the stars someone received, and average() needs its field
// in the index alongside the filters.
test('a public profile can average the ratings someone received', () => {
  assert.ok(hasIndex('ratings', ['campus_id', 'ratee_id', 'stars']));
});
