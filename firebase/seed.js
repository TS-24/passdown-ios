// Writes campuses with their pickup spots and meetup spots, which the security rules keep the app
// from writing.
//   npm --prefix firebase run seed -- seed/gcc.json
// Production reads a service-account key from GOOGLE_APPLICATION_CREDENTIALS; keep the key outside
// the repo. With FIRESTORE_EMULATOR_HOST set (`firebase emulators:exec` sets it), it seeds the emulator.
import { readFileSync } from 'node:fs';
import { initializeApp } from 'firebase-admin/app';
import { getFirestore } from 'firebase-admin/firestore';

const [file] = process.argv.slice(2);
if (!file) {
  console.error('Usage: npm --prefix firebase run seed -- <campus file>');
  process.exit(1);
}

const projectId = process.env.GCLOUD_PROJECT ?? 'passdown-dc06f';
initializeApp({ projectId });
const db = getFirestore();
const batch = db.batch();
const campuses = JSON.parse(readFileSync(file, 'utf8'));
for (const { id, areas, meetup_spots: meetupSpots = [], ...campus } of campuses) {
  batch.set(db.doc(`campuses/${id}`), campus);
  for (const { id: areaID, ...area } of areas) {
    batch.set(db.doc(`campuses/${id}/areas/${areaID}`), area);
  }
  for (const { id: spotID, ...spot } of meetupSpots) {
    batch.set(db.doc(`campuses/${id}/meetup_spots/${spotID}`), spot);
  }
}
await batch.commit();
const target = process.env.FIRESTORE_EMULATOR_HOST ? `the emulator (${projectId})` : projectId;
console.log(`Seeded ${campuses.map((campus) => campus.name).join(', ')} in ${target}`);
