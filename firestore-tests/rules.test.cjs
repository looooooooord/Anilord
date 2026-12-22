// Anilord — Firestore security rules tests.
//
// Runs against the Firestore emulator through
// `npm test` in this folder (firebase emulators:exec). Every rule is asserted
// in both directions: what must be allowed and what must be denied.
'use strict';

const { after, before, beforeEach, describe, it } = require('node:test');
const assert = require('node:assert');

const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require('@firebase/rules-unit-testing');

const {
  Timestamp,
  collection,
  deleteDoc,
  doc,
  getDoc,
  getDocs,
  serverTimestamp,
  setDoc,
  updateDoc,
  writeBatch,
} = require('firebase/firestore');

const PROJECT_ID = 'demo-anilord';
const DAY_MS = 24 * 60 * 60 * 1000;
const YEAR_MS = 365 * DAY_MS;

let testEnv;

const alice = () =>
  testEnv.authenticatedContext('alice', {
    email: 'alice@example.com',
    email_verified: true,
  });
const bob = () =>
  testEnv.authenticatedContext('bob', {
    email: 'bob@example.com',
    email_verified: true,
  });
const unverified = () =>
  testEnv.authenticatedContext('carol', {
    email: 'carol@example.com',
    email_verified: false,
  });
const anonymous = () => testEnv.unauthenticatedContext();

const aliceDb = () => alice().firestore();
const bobDb = () => bob().firestore();

const born = (years) =>
  Timestamp.fromDate(new Date(Date.now() - years * YEAR_MS));

/**
 * A timestamp that came from the client clock, never from the server. It is a
 * minute in the past on purpose: a client value taken at "now" can match the
 * emulator's request.time to the millisecond, the rule then accepts it, and
 * the test fails with "Expected request to fail, but it succeeded."
 */
const clientTime = () => Timestamp.fromMillis(Date.now() - 60 * 1000);

/** The exact minimal document registration/Google writes. */
function minimalProfile(overrides = {}) {
  return {
    displayName: '',
    username: '',
    email: 'alice@example.com',
    providers: ['email'],
    syncEnabled: true,
    profileComplete: false,
    createdAt: serverTimestamp(),
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

async function createMinimal(db, data = minimalProfile(), uid = 'alice') {
  return setDoc(doc(db, `users/${uid}`), data);
}

/**
 * Completes a profile atomically: all required fields plus the handle claim.
 */
async function completeProfile(
  db,
  {
    uid = 'alice',
    username = 'alice1',
    displayName = 'Alice',
    years = 20,
    country = 'SA',
  } = {},
) {
  const batch = writeBatch(db);
  batch.set(doc(db, `usernames/${username}`), {
    uid,
    createdAt: serverTimestamp(),
  });
  batch.update(doc(db, `users/${uid}`), {
    displayName,
    username,
    birthDate: born(years),
    age: years,
    country,
    profileComplete: true,
    updatedAt: serverTimestamp(),
  });
  return batch.commit();
}

/** Creates a complete profile ready for tests. */
async function seedComplete(db, uid = 'alice') {
  await createMinimal(db, minimalProfile(), uid);
  await completeProfile(db, { uid });
}

function animeRef() {
  return { sourceId: 's', key: 'k', path: null };
}

function episodeRef() {
  return { sourceId: 's', animeKey: 'k', key: 'ep', animePath: null };
}

function libraryEntry(overrides = {}) {
  return {
    animeRef: animeRef(),
    snapshot: {
      ref: animeRef(),
      title: 'One Piece',
      alternativeTitle: null,
      coverUrl: 'https://example.com/a.jpg',
      bannerUrl: null,
      genres: ['Action'],
      rating: 8.5,
      status: null,
      type: null,
      year: 1999,
      totalEpisodes: 1000,
      dubbed: false,
    },
    section: 'watching',
    addedAt: new Date().toISOString(),
    schemaVersion: 1,
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

function libraryTombstone(overrides = {}) {
  return {
    deleted: true,
    animeRef: animeRef(),
    schemaVersion: 1,
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

function progressDoc(overrides = {}) {
  return {
    animeRef: animeRef(),
    episodeRef: episodeRef(),
    episodeNumber: 1,
    positionMs: 120000,
    durationMs: 1440000,
    isWatched: false,
    animeTitle: 'One Piece',
    coverUrl: '',
    schemaVersion: 1,
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

function progressTombstone(overrides = {}) {
  return {
    deleted: true,
    episodeRef: episodeRef(),
    schemaVersion: 1,
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

function statsDoc(overrides = {}) {
  return {
    date: '2026-12-20T00:00:00.000',
    watchedSeconds: 600,
    episodes: 1,
    animeSeconds: {},
    genreSeconds: {},
    hourSeconds: Array(24).fill(0),
    schemaVersion: 1,
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

function settingsDoc(overrides = {}) {
  return {
    values: { theme: 'dark', episodeLayout: 'grid' },
    schemaVersion: 1,
    updatedAt: serverTimestamp(),
    ...overrides,
  };
}

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { host: '127.0.0.1', port: 8080 },
  });
  testEnv.clearFirestore();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

after(async () => {
  await testEnv.cleanup();
});

describe('users/{uid} profile document', () => {
  it('lets the owner create the minimal profile and read it', async () => {
    const db = aliceDb();
    await assertSucceeds(createMinimal(db));
    await assertSucceeds(getDoc(doc(db, 'users/alice')));
  });

  it('denies another user and an anonymous reader', async () => {
    await assertSucceeds(createMinimal(aliceDb()));
    await assertFails(getDoc(doc(bobDb(), 'users/alice')));
    await assertFails(updateDoc(doc(bobDb(), 'users/alice'), { displayName: 'Hijack', updatedAt: serverTimestamp() }));
    await assertFails(getDoc(doc(anonymous().firestore(), 'users/alice')));
    await assertFails(setDoc(doc(anonymous().firestore(), 'users/alice'), minimalProfile()));
  });

  it('refuses a client clock for createdAt/updatedAt', async () => {
    await assertFails(
      createMinimal(
        aliceDb(),
        minimalProfile({
          createdAt: clientTime(),
          updatedAt: clientTime(),
        }),
      ),
    );
  });

  it('keeps createdAt immutable and updatedAt at server time', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        createdAt: Timestamp.fromDate(new Date(0)),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        displayName: 'Client clock',
        updatedAt: clientTime(),
      }),
    );
  });

  it('rejects a forged or changed email', async () => {
    await assertFails(createMinimal(aliceDb(), minimalProfile({ email: 'forged@example.com' })));
    await assertSucceeds(createMinimal(aliceDb()));
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        email: 'forged@example.com',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(completeProfile(aliceDb()));
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        email: 'other@example.com',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('refuses a complete profile at creation and refuses skipping fields', async () => {
    const db = aliceDb();
    await assertFails(
      createMinimal(db, minimalProfile({ profileComplete: true })),
    );
    await assertFails(
      createMinimal(db, minimalProfile({ username: 'alice1', profileComplete: false })),
    );
    await assertSucceeds(createMinimal(db));

    // Trying to flip complete with missing birth date/country.
    await assertFails(
      updateDoc(doc(db, 'users/alice'), {
        displayName: 'Alice',
        username: 'alice1',
        profileComplete: true,
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db, 'users/alice'), {
        displayName: '',
        birthDate: born(20),
        age: 20,
        country: 'SA',
        profileComplete: true,
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('accepts the atomic completion transaction and rejects bad ages/countries', async () => {
    await assertSucceeds(createMinimal(aliceDb()));
    await assertFails(
      completeProfile(aliceDb(), { years: 12 }),
    );
    await assertFails(
      completeProfile(aliceDb(), { country: 'sa' }),
    );
    await assertFails(
      completeProfile(aliceDb(), { username: 'A' }),
    );
    await assertSucceeds(completeProfile(aliceDb()));
    await assertSucceeds(getDoc(doc(aliceDb(), 'users/alice')));
  });

  it('keeps birth date and country immutable once set', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    const db = aliceDb();
    await assertFails(
      updateDoc(doc(db, 'users/alice'), {
        birthDate: born(30),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db, 'users/alice'), {
        country: 'EG',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice'), {
        preferredLanguage: 'ar',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('enforces the one-change-per-7-days username cooldown and frees the old handle', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    const db = aliceDb();

    // A rename that does not release the old handle is refused.
    await assertFails(
      writeBatch(db)
        .set(doc(db, 'usernames/alice2'), { uid: 'alice', createdAt: serverTimestamp() })
        .update(doc(db, 'users/alice'), {
          username: 'alice2',
          usernameChangedAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );

    // Correct rename: claim new, release old, stamp the change.
    await assertSucceeds(
      writeBatch(db)
        .set(doc(db, 'usernames/alice2'), { uid: 'alice', createdAt: serverTimestamp() })
        .delete(doc(db, 'usernames/alice1'))
        .update(doc(db, 'users/alice'), {
          username: 'alice2',
          usernameChangedAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );

    // A second rename inside 7 days is refused even with server time.
    await assertFails(
      writeBatch(db)
        .set(doc(db, 'usernames/alice3'), { uid: 'alice', createdAt: serverTimestamp() })
        .delete(doc(db, 'usernames/alice2'))
        .update(doc(db, 'users/alice'), {
          username: 'alice3',
          usernameChangedAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );

    // A forged client stamp is refused too.
    await assertFails(
      writeBatch(db)
        .set(doc(db, 'usernames/alice3'), { uid: 'alice', createdAt: serverTimestamp() })
        .delete(doc(db, 'usernames/alice2'))
        .update(doc(db, 'users/alice'), {
          username: 'alice3',
          usernameChangedAt: Timestamp.fromDate(new Date(0)),
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );

    // Seed a change 8 days ago: the next rename is allowed.
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await updateDoc(doc(context.firestore(), 'users/alice'), {
        usernameChangedAt: Timestamp.fromDate(new Date(Date.now() - 8 * DAY_MS)),
      });
    });
    await assertSucceeds(
      writeBatch(db)
        .set(doc(db, 'usernames/alice3'), { uid: 'alice', createdAt: serverTimestamp() })
        .delete(doc(db, 'usernames/alice2'))
        .update(doc(db, 'users/alice'), {
          username: 'alice3',
          usernameChangedAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );
  });

  it('enforces the one-change-per-24-hours display name cooldown', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    const db = aliceDb();
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice'), {
        displayName: 'Alice A.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db, 'users/alice'), {
        displayName: 'Alice B.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db, 'users/alice'), {
        displayName: 'Alice B.',
        displayNameChangedAt: Timestamp.fromDate(new Date(0)),
        updatedAt: serverTimestamp(),
      }),
    );
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await updateDoc(doc(context.firestore(), 'users/alice'), {
        displayNameChangedAt: Timestamp.fromDate(new Date(Date.now() - 25 * 60 * 60 * 1000)),
      });
    });
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice'), {
        displayName: 'Alice B.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('forbids setting a change stamp when the value did not change', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  });
});

describe('usernames/{username} claims', () => {
  it('allows claiming a free handle only with the completing profile', async () => {
    await assertSucceeds(createMinimal(aliceDb()));
    await assertSucceeds(completeProfile(aliceDb()));
    await assertSucceeds(getDoc(doc(aliceDb(), 'usernames/alice1')));
  });

  it('treats an existing handle as taken', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    const db = bobDb();
    await assertSucceeds(createMinimal(db, minimalProfile({ email: 'bob@example.com', providers: ['google'] }), 'bob'));
    const batch = writeBatch(db);
    batch.set(doc(db, 'usernames/alice1'), { uid: 'bob', createdAt: serverTimestamp() });
    batch.update(doc(db, 'users/bob'), {
      displayName: 'Bob',
      username: 'alice1',
      birthDate: born(20),
      age: 20,
      country: 'SA',
      profileComplete: true,
      updatedAt: serverTimestamp(),
    });
    await assertFails(batch.commit());
  });

  it('rejects a claim that does not match the profile username', async () => {
    await assertSucceeds(createMinimal(aliceDb()));
    const db = aliceDb();
    const batch = writeBatch(db);
    batch.set(doc(db, 'usernames/someone-else'), { uid: 'alice', createdAt: serverTimestamp() });
    batch.update(doc(db, 'users/alice'), {
      displayName: 'Alice',
      username: 'alice1',
      birthDate: born(20),
      age: 20,
      country: 'SA',
      profileComplete: true,
      updatedAt: serverTimestamp(),
    });
    await assertFails(batch.commit());
  });

  it('rejects a claim on behalf of another user', async () => {
    await assertSucceeds(createMinimal(aliceDb()));
    await assertSucceeds(createMinimal(bobDb(), minimalProfile({ email: 'bob@example.com' }), 'bob'));
    await assertFails(
      setDoc(doc(bobDb(), 'usernames/bobby'), {
        uid: 'alice',
        createdAt: serverTimestamp(),
      }),
    );
  });

  it('never lists handles and never updates one', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    await assertFails(getDocs(collection(aliceDb(), 'usernames')));
    await assertFails(getDocs(collection(anonymous().firestore(), 'usernames')));
    await assertFails(
      updateDoc(doc(aliceDb(), 'usernames/alice1'), {
        uid: 'alice',
        createdAt: serverTimestamp(),
      }),
    );
  });

  it('only lets the owner delete a handle, and not while it is still active', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    await assertFails(deleteDoc(doc(bobDb(), 'usernames/alice1')));
    // Deleting the active handle while the profile still points at it fails.
    await assertFails(deleteDoc(doc(aliceDb(), 'usernames/alice1')));
    // Deleting profile + handle together (account deletion) succeeds.
    const db = aliceDb();
    await assertSucceeds(
      writeBatch(db)
        .delete(doc(db, 'usernames/alice1'))
        .delete(doc(db, 'users/alice'))
        .commit(),
    );
    await assertSucceeds(getDoc(doc(db, 'usernames/alice1')));
  });
});

describe('email verification gate', () => {
  it('lets an unverified account complete its profile and handle', async () => {
    const db = unverified().firestore();
    await assertSucceeds(
      createMinimal(db, minimalProfile({ email: 'carol@example.com' }), 'carol'),
    );
    await assertSucceeds(
      completeProfile(db, { uid: 'carol', username: 'carol1', displayName: 'Carol' }),
    );
  });

  it('denies sync data to an unverified account', async () => {
    const db = unverified().firestore();
    await assertFails(
      setDoc(doc(db, 'users/carol/library/one-piece'), libraryEntry()),
    );
  });

  it('allows sync data to a verified owner only', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    await assertSucceeds(
      setDoc(doc(aliceDb(), 'users/alice/library/one-piece'), libraryEntry()),
    );
    await assertFails(getDoc(doc(bobDb(), 'users/alice/library/one-piece')));
    await assertFails(
      setDoc(doc(aliceDb(), 'users/bob/library/one-piece'), libraryEntry()),
    );
    await assertFails(deleteDoc(doc(bobDb(), 'users/alice/library/one-piece')));
  });
});

describe('sync collections schema', () => {
  it('accepts valid library entries and tombstones, and rejects invalid ones', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    const db = aliceDb();
    const path = (id) => doc(db, `users/alice/library/${id}`);
    await assertSucceeds(setDoc(path('one-piece'), libraryEntry()));
    await assertSucceeds(setDoc(path('removed'), libraryTombstone()));
    // Tombstone must be deleted: true.
    await assertFails(setDoc(path('bad1'), libraryTombstone({ deleted: false })));
    // Unknown key.
    await assertFails(setDoc(path('bad2'), libraryEntry({ extra: 'x' })));
    // Wrong section.
    await assertFails(setDoc(path('bad3'), libraryEntry({ section: 'hidden' })));
    // Client clock.
    await assertFails(
      setDoc(path('bad4'), libraryEntry({ updatedAt: clientTime() })),
    );
    // Oversized title.
    await assertFails(
      setDoc(
        path('bad5'),
        libraryEntry({
          snapshot: { ...libraryEntry().snapshot, title: 'x'.repeat(301) },
        }),
      ),
    );
    // Unknown snapshot key.
    await assertFails(
      setDoc(
        path('bad6'),
        libraryEntry({ snapshot: { ...libraryEntry().snapshot, extra: true } }),
      ),
    );
  });

  it('accepts valid progress and tombstones, and rejects invalid ones', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    const db = aliceDb();
    const path = (id) => doc(db, `users/alice/progress/${id}`);
    await assertSucceeds(setDoc(path('p1'), progressDoc()));
    await assertSucceeds(setDoc(path('p2'), progressTombstone()));
    await assertFails(setDoc(path('bad1'), progressDoc({ positionMs: -1 })));
    await assertFails(setDoc(path('bad2'), progressDoc({ isWatched: 'yes' })));
    await assertFails(setDoc(path('bad3'), progressDoc({ extra: 1 })));
    await assertFails(
      setDoc(path('bad4'), progressDoc({ updatedAt: clientTime() })),
    );
    await assertFails(setDoc(path('bad5'), progressTombstone({ episodeRef: {} })));
  });

  it('accepts valid stats and settings and rejects invalid shapes', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    const db = aliceDb();
    const stats = (day) => doc(db, `users/alice/stats/${day}`);
    await assertSucceeds(setDoc(stats('2026-12-20'), statsDoc()));
    await assertFails(setDoc(stats('not-a-day'), statsDoc()));
    await assertFails(setDoc(stats('2026-12-21'), statsDoc({ hourSeconds: Array(23).fill(0) })));
    await assertFails(setDoc(stats('2026-12-22'), statsDoc({ episodes: -1 })));
    await assertFails(setDoc(stats('2026-12-23'), statsDoc({ deleted: true })));
    await assertFails(
      setDoc(stats('2026-12-24'), statsDoc({ updatedAt: clientTime() })),
    );

    const settings = doc(db, 'users/alice/settings/app');
    await assertSucceeds(setDoc(settings, settingsDoc()));
    await assertFails(setDoc(settings, settingsDoc({ extra: true })));
    await assertFails(setDoc(settings, settingsDoc({ values: 'not-a-map' })));
    const big = {};
    for (let i = 0; i < 151; i += 1) big[`k${i}`] = i;
    await assertFails(setDoc(settings, settingsDoc({ values: big })));
    await assertFails(
      setDoc(doc(db, 'users/alice/settings/other'), settingsDoc()),
    );
  });

  it('denies writes to other subcollections including old ones', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    const db = aliceDb();
    await assertFails(setDoc(doc(db, 'users/alice/searches/x'), { q: 'x' }));
    await assertFails(setDoc(doc(db, 'users/alice/notifications/x'), { title: 'x' }));
    await assertFails(getDoc(doc(db, 'users/alice/searches/x')));
  });
});

describe('avatar and clock documents', () => {
  it('accepts a server clock document only with server time', async () => {
    await assertSucceeds(createMinimal(aliceDb()));
    const db = aliceDb();
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/meta/clock'), { updatedAt: serverTimestamp() }),
    );
    await assertFails(
      setDoc(doc(db, 'users/alice/meta/clock'), {
        updatedAt: clientTime(),
      }),
    );
    await assertFails(
      setDoc(doc(bobDb(), 'users/alice/meta/clock'), { updatedAt: serverTimestamp() }),
    );
  });

  it('accepts a compressed image and refuses oversized or extra fields', async () => {
    await assertSucceeds(createMinimal(aliceDb()));
    const db = aliceDb();
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/meta/avatar'), {
        data: 'data:image/jpeg;base64,AAAA',
        contentType: 'image/jpeg',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db, 'users/alice/meta/avatar'), {
        data: 'x'.repeat(55001),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db, 'users/alice/meta/avatar'), {
        data: 'data:image/jpeg;base64,AAAA',
        updatedAt: serverTimestamp(),
        extra: true,
      }),
    );
    await assertFails(
      setDoc(doc(bobDb(), 'users/alice/meta/avatar'), {
        data: 'data:image/jpeg;base64,AAAA',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db, 'users/alice/meta/other'), { data: 'x', updatedAt: serverTimestamp() }),
    );
  });
});

describe('reports', () => {
  it('accepts a well-formed report and refuses the rest', async () => {
    const db = aliceDb();
    await assertSucceeds(
      setDoc(doc(db, 'reports/r1'), {
        type: 'playback',
        note: 'The episode stopped.',
        uid: 'alice',
        createdAt: serverTimestamp(),
      }),
    );
    await assertFails(setDoc(doc(db, 'reports/r2'), { note: 'missing type' }));
    await assertFails(
      setDoc(doc(db, 'reports/r3'), {
        type: 'playback',
        note: 'x'.repeat(501),
        createdAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db, 'reports/r4'), {
        type: 'playback',
        uid: 'bob',
        createdAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db, 'reports/r5'), {
        type: 'playback',
        createdAt: serverTimestamp(),
        extra: true,
      }),
    );
    await assertFails(getDoc(doc(db, 'reports/r1')));
    await assertFails(
      setDoc(doc(anonymous().firestore(), 'reports/r6'), {
        type: 'playback',
        createdAt: serverTimestamp(),
      }),
    );
  });
});

describe('everything else stays closed', () => {
  it('denies any other collection', async () => {
    const db = aliceDb();
    await assertFails(setDoc(doc(db, 'catalogue/one-piece'), { title: 'x' }));
    await assertFails(getDoc(doc(db, 'catalogue/one-piece')));
  });
});
