import { after, before, beforeEach, test } from 'node:test';
import { readFileSync } from 'node:fs';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';
import {
  collection, deleteDoc, doc, getDoc, getDocs, limit, orderBy, query,
  serverTimestamp, setDoc, setLogLevel, Timestamp, updateDoc, where,
} from 'firebase/firestore';
import { deleteObject, getBytes, listAll, ref, uploadBytes } from 'firebase/storage';

setLogLevel('silent'); // refused requests are what these tests are about

let env, ann, bob, stranger;

before(async () => {
  env = await initializeTestEnvironment({
    projectId: 'demo-firebase-kit',
    firestore: { rules: readFileSync('firestore.rules', 'utf8') },
    storage: { rules: readFileSync('storage.rules', 'utf8') },
  });
  ann = env.authenticatedContext('ann');
  bob = env.authenticatedContext('bob');
  stranger = env.unauthenticatedContext();
});
beforeEach(async () => {
  await env.clearFirestore();
  await env.clearStorage();
});
after(() => env.cleanup());

const post = (changes = {}) => ({
  authorId: 'ann',
  title: 'Sunrise',
  content: 'At the lake',
  images: ['posts/ann/p1/0'],
  createdAt: serverTimestamp(),
  ...changes,
});
const write = (who, changes, id = 'p1') =>
  setDoc(doc(who.firestore(), 'posts', id), post(changes));
const stored = () =>
  env.withSecurityRulesDisabled((admin) => write(admin, { createdAt: Timestamp.now() }));

test('a member writes posts in his own name only', async () => {
  await assertSucceeds(write(ann));
  await assertFails(write(bob, { images: [] }, 'p2'));
  await assertFails(write(stranger, { images: [] }, 'p3'));
});

test('a post has the agreed form', async () => {
  const wrong = {
    'no title': { title: '' },
    'long title': { title: 'x'.repeat(121) },
    'title is a number': { title: 5 },
    'long text': { content: 'x'.repeat(5001) },
    'extra field': { pinned: true },
    'own clock': { createdAt: Timestamp.fromMillis(4102444800000) },
    'images is text': { images: 'posts/ann/p1/0' },
    'five images': { images: [0, 1, 2, 3, 4].map((n) => `posts/ann/p1/${n}`) },
    'picture of somebody else': { images: ['posts/bob/p1/0'] },
    'picture of another post': { images: ['posts/ann/p2/0'] },
    'last picture is foreign': {
      images: ['posts/ann/p1/0', 'posts/ann/p1/1', 'posts/ann/p1/2', 'posts/bob/p1/3'],
    },
    'address from the web': { images: ['https://example.com/posts/ann/p1/0'] },
    'one picture twice': { images: ['posts/ann/p1/0', 'posts/ann/p1/0'] },
  };
  for (const [name, changes] of Object.entries(wrong)) {
    await assertFails(write(ann, changes)).catch(() => {
      throw new Error(`was accepted: ${name}`);
    });
  }
  // The writer chooses the id. It must not work as a pattern.
  await assertFails(write(ann, { images: ['posts/bob/p1/0'] }, 'x|.*'));
  await assertFails(write(ann, { images: ['posts/ann/p2/0'] }, 'p.'));
  await assertSucceeds(
    write(ann, { images: [0, 1, 2, 3].map((n) => `posts/ann/p1/${n}`), content: '' }),
  );
});

test('a post does not change, and only its author deletes it', async () => {
  await stored();
  const mine = doc(ann.firestore(), 'posts/p1');
  await assertFails(updateDoc(mine, { title: 'Sunset' }));
  await assertFails(updateDoc(mine, { authorId: 'bob' }));
  await assertFails(deleteDoc(doc(bob.firestore(), 'posts/p1')));
  await assertFails(deleteDoc(doc(stranger.firestore(), 'posts/p1')));
  await assertSucceeds(deleteDoc(mine));
});

test('members read, but not everything at once', async () => {
  await stored();
  const posts = (who) => query(collection(who.firestore(), 'posts'), orderBy('createdAt', 'desc'));
  await assertSucceeds(getDoc(doc(bob.firestore(), 'posts/p1')));
  await assertSucceeds(getDocs(query(posts(bob), limit(50))));
  await assertFails(getDocs(query(posts(bob), limit(51))));
  await assertFails(getDocs(posts(bob)));
  await assertFails(getDoc(doc(stranger.firestore(), 'posts/p1')));
  await assertFails(getDocs(query(posts(stranger), limit(1))));
});

test('a profile belongs to one member and holds no e-mail address', async () => {
  const profile = (who, uid = 'ann') => doc(who.firestore(), 'users', uid);
  const data = { displayName: 'Ann', createdAt: serverTimestamp() };
  await assertFails(setDoc(profile(bob), data));
  await assertFails(setDoc(profile(ann), { ...data, email: 'ann@example.com' }));
  await assertFails(setDoc(profile(ann), { ...data, displayName: 'x'.repeat(61) }));
  await assertSucceeds(setDoc(profile(ann), data));
  await assertFails(updateDoc(profile(ann), { role: 'admin' }));
  await assertSucceeds(getDoc(profile(bob)));
  await assertFails(getDoc(profile(stranger)));
  await assertFails(
    getDocs(query(collection(bob.firestore(), 'users'), where('displayName', '==', 'Ann'))),
  );
});

test('every other collection is closed', async () => {
  await assertFails(setDoc(doc(ann.firestore(), 'secrets/s1'), { a: 1 }));
  await assertFails(getDoc(doc(ann.firestore(), 'secrets/s1')));
});

test('pictures: own folder, real type, limited size, never exchanged', async () => {
  const png = { contentType: 'image/png' };
  const bytes = new Uint8Array(100);
  const at = (who, path) => ref(who.storage(), path);

  await assertSucceeds(uploadBytes(at(ann, 'posts/ann/p1/0'), bytes, png));
  await assertFails(uploadBytes(at(ann, 'posts/ann/p1/0'), bytes, png));
  await assertFails(uploadBytes(at(ann, 'posts/bob/p1/0'), bytes, png));
  await assertFails(uploadBytes(at(stranger, 'posts/ann/p1/1'), bytes, png));
  await assertFails(uploadBytes(at(ann, 'posts/ann/p1/page'), bytes, png));
  await assertFails(uploadBytes(at(ann, 'posts/ann/p1/4'), bytes, png));
  await assertFails(uploadBytes(at(ann, 'elsewhere/0'), bytes, png));
  for (const contentType of ['text/html', 'image/svg+xml']) {
    await assertFails(uploadBytes(at(ann, 'posts/ann/p1/2'), bytes, { contentType }));
  }
  const big = new Uint8Array(5 * 1024 * 1024);
  await assertFails(uploadBytes(at(ann, 'posts/ann/p1/3'), big, png));

  await assertSucceeds(getBytes(at(bob, 'posts/ann/p1/0')));
  await assertFails(getBytes(at(stranger, 'posts/ann/p1/0')));
  await assertFails(listAll(at(bob, 'posts/ann')));
  await assertFails(listAll(at(bob, 'posts/ann/p1')));
  await assertFails(deleteObject(at(bob, 'posts/ann/p1/0')));
  await assertSucceeds(deleteObject(at(ann, 'posts/ann/p1/0')));
});
