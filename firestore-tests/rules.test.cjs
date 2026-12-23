// Anilord — Firestore security rules tests.
//
// Runs against the Firestore emulator through
// `npm test` in this folder (firebase emulators:exec). Every rule is asserted
// in both directions: what must be allowed and what must be denied.
'use strict';

const { after, before, beforeEach, describe, it } = require('node:test');
const assert = require('node:assert');
const fs = require('node:fs');
const path = require('node:path');

const {
  initializeTestEnvironment,
  assertFails,
  assertSucceeds,
} = require('@firebase/rules-unit-testing');

const {
  Timestamp,
  collection,
  deleteDoc,
  deleteField,
  doc,
  getDoc,
  getDocs,
  orderBy,
  query,
  serverTimestamp,
  setDoc,
  updateDoc,
  where,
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
    values: {
      'appearance.themeMode': 'dark',
      'appearance.amoledBlack': true,
      'appearance.cardLayout': 'grid',
      'appearance.textScale': 'normal',
      'appearance.digits': 'western',
      'appearance.density': 'comfortable',
      'appearance.locale': 'ar',
      'settings.contentKinds': '["tv","movie"]',
      'settings.adultContent': false,
      'library.sort': 'recent',
      'library.sortAscending': false,
      'library.continueHidden': ['opaque-ref-1'],
      'explore.recentSearches': ['one piece'],
      'player.preferences': '{"quality":"auto"}',
      'player.animeOptions': '{"k":{"source":1}}',
      'player.serverScores': '{"s":1}',
      'search.vocab.safe': '["one piece"]',
      'search.vocab.adult': '[]',
    },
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

describe('AUTH-01 missing-document completion', () => {
  it('creates a fully completed profile when the handle is reserved in the same batch', async () => {
    const db = aliceDb();
    const batch = writeBatch(db);
    batch.set(doc(db, 'usernames/alice1'), {
      uid: 'alice',
      createdAt: serverTimestamp(),
    });
    batch.set(doc(db, 'users/alice'), {
      displayName: 'Alice',
      username: 'alice1',
      email: 'alice@example.com',
      birthDate: born(20),
      age: 20,
      country: 'SA',
      providers: ['email'],
      syncEnabled: true,
      profileComplete: true,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    await assertSucceeds(batch.commit());
    await assertSucceeds(getDoc(doc(db, 'users/alice')));
  });

  it('refuses completed creation without a reserved handle or with a foreign handle', async () => {
    const db = aliceDb();
    const completed = {
      displayName: 'Alice',
      username: 'alice1',
      email: 'alice@example.com',
      birthDate: born(20),
      age: 20,
      country: 'SA',
      providers: ['email'],
      syncEnabled: true,
      profileComplete: true,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    };
    await assertFails(setDoc(doc(db, 'users/alice'), completed));

    const batchNoHandle = writeBatch(db);
    batchNoHandle.set(doc(db, 'users/alice'), completed);
    await assertFails(batchNoHandle.commit());

    await seedComplete(aliceDb());
    const bob = bobDb();
    const batchTaken = writeBatch(bob);
    batchTaken.set(doc(bob, 'usernames/alice1'), {
      uid: 'bob',
      createdAt: serverTimestamp(),
    });
    batchTaken.set(doc(bob, 'users/bob'), {
      ...completed,
      email: 'bob@example.com',
    });
    await assertFails(batchTaken.commit());
  });

  it('still refuses an incomplete or malformed completed creation', async () => {
    const db = aliceDb();
    const batch = writeBatch(db);
    batch.set(doc(db, 'usernames/alice1'), {
      uid: 'alice',
      createdAt: serverTimestamp(),
    });
    batch.set(doc(db, 'users/alice'), {
      displayName: 'Alice',
      username: 'alice1',
      email: 'alice@example.com',
      birthDate: born(12),
      age: 12,
      country: 'SA',
      providers: ['email'],
      syncEnabled: true,
      profileComplete: true,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    await assertFails(batch.commit());
  });
});

describe('AUTH-02 legacy avatarUrl transition', () => {
  async function seedLegacy() {
    await seedComplete(aliceDb());
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await updateDoc(doc(context.firestore(), 'users/alice'), {
        avatarUrl: 'data:image/jpeg;base64,AAAA',
      });
    });
  }

  it('accepts an update that keeps the legacy avatar unchanged', async () => {
    await seedLegacy();
    await assertSucceeds(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        preferredLanguage: 'en',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('accepts the one-time migration that deletes the legacy avatar', async () => {
    await seedLegacy();
    await assertSucceeds(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        avatarUrl: deleteField(),
        preferredLanguage: 'ar',
        updatedAt: serverTimestamp(),
      }),
    );
    const snap = await getDoc(doc(aliceDb(), 'users/alice'));
    assert.strictEqual(snap.data().avatarUrl, undefined);
  });

  it('rejects changing the avatarUrl in place and rejects it on create', async () => {
    await seedLegacy();
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        avatarUrl: 'data:image/jpeg;base64,BBBB',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        avatarUrl: 'x'.repeat(55001),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      createMinimal(aliceDb(), minimalProfile({ avatarUrl: 'data:image/jpeg;base64,AAAA' })),
    );
  });
});

describe('AUTH-03 deletion marker and handle release', () => {
  it('accepts the deletionPending marker on the owned profile', async () => {
    await seedComplete(aliceDb());
    await assertSucceeds(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        deletionPending: true,
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        deletionPending: false,
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('requires deleting the handle in the same batch as the profile', async () => {
    await assertSucceeds(seedComplete(aliceDb()));
    const db = aliceDb();
    await assertFails(deleteDoc(doc(db, 'users/alice')));
    await assertFails(writeBatch(db).delete(doc(db, 'users/alice')).commit());
    await assertSucceeds(
      writeBatch(db)
        .delete(doc(db, 'usernames/alice1'))
        .delete(doc(db, 'users/alice'))
        .commit(),
    );
  });
});

describe('RULES-01 problem report schema', () => {
  function fullReport(overrides = {}) {
    return {
      type: 'bad_quality',
      uid: 'alice',
      note: 'The video is blurry.',
      animeTitle: 'One Piece',
      episodeNumber: 12,
      sourceIndex: 2,
      serverIndex: 1,
      appVersion: '1.2.3',
      deviceModel: 'android',
      osVersion: 'Android 15',
      createdAt: serverTimestamp(),
      ...overrides,
    };
  }

  it('accepts every validated metadata field and all six machine types', async () => {
    const db = aliceDb();
    await assertSucceeds(setDoc(doc(db, 'reports/full'), fullReport()));
    for (const type of [
      'playback',
      'bad_quality',
      'wrong_subtitles',
      'audio_sync',
      'wrong_info',
      'other',
    ]) {
      await assertSucceeds(setDoc(doc(db, `reports/${type}`), fullReport({ type })));
    }
    await assertSucceeds(
      setDoc(doc(db, 'reports/minimal'), {
        type: 'other',
        uid: 'alice',
        createdAt: serverTimestamp(),
      }),
    );
  });

  it('rejects translated or unknown types, bad ranges, forged uid and client time', async () => {
    const db = aliceDb();
    await assertFails(setDoc(doc(db, 'reports/arabic'), fullReport({ type: 'جودة سيئة' })));
    await assertFails(setDoc(doc(db, 'reports/unknown'), fullReport({ type: 'spam' })));
    await assertFails(setDoc(doc(db, 'reports/source'), fullReport({ sourceIndex: 4 })));
    await assertFails(setDoc(doc(db, 'reports/source-zero'), fullReport({ sourceIndex: 0 })));
    await assertFails(setDoc(doc(db, 'reports/source-name'), fullReport({ sourceIndex: 'anime4up' })));
    await assertFails(setDoc(doc(db, 'reports/server'), fullReport({ serverIndex: 51 })));
    await assertFails(setDoc(doc(db, 'reports/episode'), fullReport({ episodeNumber: 0 })));
    await assertFails(setDoc(doc(db, 'reports/title'), fullReport({ animeTitle: 'x'.repeat(201) })));
    await assertFails(setDoc(doc(db, 'reports/app'), fullReport({ appVersion: 'x'.repeat(33) })));
    await assertFails(setDoc(doc(db, 'reports/device'), fullReport({ deviceModel: 'x'.repeat(65) })));
    await assertFails(setDoc(doc(db, 'reports/uid'), fullReport({ uid: 'bob' })));
    await assertFails(setDoc(doc(db, 'reports/clock'), fullReport({ createdAt: clientTime() })));
    await assertFails(setDoc(doc(db, 'reports/extra'), fullReport({ sourceId: 'anime4up' })));
    await assertFails(setDoc(doc(db, 'reports/old'), fullReport({ androidVersion: '15' })));
    await assertFails(
      setDoc(doc(anonymous().firestore(), 'reports/anon'), {
        type: 'playback',
        uid: 'alice',
        createdAt: serverTimestamp(),
      }),
    );
  });

  it('is create-only: no reads, lists, updates or deletes', async () => {
    const db = aliceDb();
    await assertSucceeds(setDoc(doc(db, 'reports/r1'), fullReport()));
    await assertFails(getDoc(doc(db, 'reports/r1')));
    await assertFails(getDocs(collection(db, 'reports')));
    await assertFails(updateDoc(doc(db, 'reports/r1'), { note: 'changed' }));
    await assertFails(deleteDoc(doc(db, 'reports/r1')));
  });
});

describe('RULES-02 nested validation and limits', () => {
  it('rejects abused statistics maps and values', async () => {
    await seedComplete(aliceDb());
    const db = aliceDb();
    const stats = (day) => doc(db, `users/alice/stats/${day}`);
    const manyAnime = {};
    for (let i = 0; i < 301; i += 1) manyAnime[`a${i}`] = 1;
    const manyGenres = {};
    for (let i = 0; i < 101; i += 1) manyGenres[`g${i}`] = 1;
    await assertFails(setDoc(stats('2026-12-01'), statsDoc({ animeSeconds: manyAnime })));
    await assertFails(setDoc(stats('2026-12-02'), statsDoc({ genreSeconds: manyGenres })));
    const bigHour = Array(24).fill(0);
    bigHour[5] = 86401;
    await assertFails(setDoc(stats('2026-12-03'), statsDoc({ hourSeconds: bigHour })));
    const textHour = Array(24).fill(0);
    textHour[0] = '10';
    await assertFails(setDoc(stats('2026-12-04'), statsDoc({ hourSeconds: textHour })));
    await assertFails(setDoc(stats('2026-12-05'), statsDoc({ watchedSeconds: -1 })));
    await assertFails(setDoc(stats('2026-12-06'), statsDoc({ animeSeconds: [] })));
    await assertFails(setDoc(stats('2026-12-07'), statsDoc({ extra: 1 })));
  });

  it('accepts real settings keys and rejects unknown keys, wrong types and huge values', async () => {
    await seedComplete(aliceDb());
    const db = aliceDb();
    const settings = doc(db, 'users/alice/settings/app');
    await assertSucceeds(setDoc(settings, settingsDoc()));
    await assertFails(
      setDoc(settings, settingsDoc({
        values: { ...settingsDoc().values, 'unknown.key': 'x' },
      })),
    );
    await assertFails(
      setDoc(settings, settingsDoc({
        values: { ...settingsDoc().values, 'appearance.themeMode': 'purple' },
      })),
    );
    await assertFails(
      setDoc(settings, settingsDoc({
        values: { ...settingsDoc().values, 'settings.adultContent': 'yes' },
      })),
    );
    await assertFails(
      setDoc(settings, settingsDoc({
        values: { ...settingsDoc().values, 'player.preferences': 'x'.repeat(6001) },
      })),
    );
    await assertFails(
      setDoc(settings, settingsDoc({
        values: {
          ...settingsDoc().values,
          'library.continueHidden': Array(501).fill('x'),
        },
      })),
    );
    await assertFails(
      setDoc(settings, settingsDoc({
        values: {
          ...settingsDoc().values,
          'explore.recentSearches': Array(11).fill('x'),
        },
      })),
    );
    await assertFails(
      setDoc(settings, settingsDoc({
        values: { ...settingsDoc().values, 'player.animeOptions': 4 },
      })),
    );
    await assertFails(
      setDoc(settings, settingsDoc({
        values: { ...settingsDoc().values, 'appearance.locale': 'fr' },
      })),
    );
    await assertFails(
      setDoc(doc(bobDb(), 'users/alice/settings/app'), settingsDoc()),
    );
  });

  it('validates every current app write shape for progress and library', async () => {
    await seedComplete(aliceDb());
    const db = aliceDb();
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/progress/p-complete'), progressDoc({
        isWatched: true,
        nextEpisodeRef: episodeRef(),
        nextEpisodeNumber: 2,
      })),
    );
    await assertFails(
      setDoc(doc(db, 'users/alice/progress/p-bad'), progressDoc({
        nextEpisodeNumber: -1,
      })),
    );
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/library/l-nulls'), libraryEntry({
        snapshot: {
          ...libraryEntry().snapshot,
          rating: null,
          year: null,
          totalEpisodes: null,
        },
      })),
    );
    await assertFails(
      setDoc(doc(bobDb(), 'users/alice/library/l-other'), libraryEntry()),
    );
    await assertFails(
      setDoc(doc(bobDb(), 'usernames/bob2'), {
        uid: 'bob',
        createdAt: serverTimestamp(),
      }),
    );
  });
});

describe('cursor queries, tombstone cleanup and index declarations', () => {
  it('allows the owner cursor query and denies another user for every synced collection', async () => {
    const db = aliceDb();
    await seedComplete(db);
    await assertSucceeds(setDoc(doc(db, 'users/alice/library/l1'), libraryEntry()));
    await assertSucceeds(setDoc(doc(db, 'users/alice/progress/p1'), progressDoc()));
    await assertSucceeds(setDoc(doc(db, 'users/alice/stats/2026-12-20'), statsDoc()));

    const since = Timestamp.fromMillis(Date.now() - 60 * 1000);
    for (const name of ['library', 'progress', 'stats']) {
      const cursorQuery = query(
        collection(db, `users/alice/${name}`),
        where('updatedAt', '>=', since),
        orderBy('updatedAt'),
      );
      const snap = await assertSucceeds(getDocs(cursorQuery));
      assert.strictEqual(snap.size, 1, `${name} cursor query returns the changed document`);
    }

    const bob = bobDb();
    for (const name of ['library', 'progress', 'stats']) {
      const cursorQuery = query(
        collection(bob, `users/alice/${name}`),
        where('updatedAt', '>=', since),
        orderBy('updatedAt'),
      );
      await assertFails(getDocs(cursorQuery));
    }
  });

  it('lets the owner delete tombstones by id in a batch and denies other users', async () => {
    const db = aliceDb();
    await seedComplete(db);
    const libraryA = doc(db, 'users/alice/library/old-a');
    const libraryB = doc(db, 'users/alice/library/old-b');
    const progress = doc(db, 'users/alice/progress/old-p');
    await assertSucceeds(setDoc(libraryA, libraryTombstone()));
    await assertSucceeds(setDoc(libraryB, libraryTombstone()));
    await assertSucceeds(setDoc(progress, progressTombstone()));

    const batch = writeBatch(db);
    batch.delete(libraryA);
    batch.delete(libraryB);
    batch.delete(progress);
    await assertSucceeds(batch.commit());
    const remainingLibrary = await getDocs(collection(db, 'users/alice/library'));
    const remainingProgress = await getDocs(collection(db, 'users/alice/progress'));
    assert.strictEqual(remainingLibrary.size, 0);
    assert.strictEqual(remainingProgress.size, 0);

    await assertFails(
      deleteDoc(doc(bobDb(), 'users/alice/library/old-a')),
    );
    await assertFails(
      deleteDoc(doc(bobDb(), 'users/alice/progress/old-p')),
    );
  });

  it('declares ascending single-field updatedAt indexes for cursor queries', () => {
    const raw = fs.readFileSync(path.join(__dirname, '..', 'firestore.indexes.json'), 'utf8');
    const config = JSON.parse(raw);
    assert.ok(Array.isArray(config.indexes));
    assert.strictEqual(config.indexes.length, 0, 'no composite indexes are required');
    const overrides = new Map(
      (config.fieldOverrides || []).map((entry) => [entry.collectionGroup, entry]),
    );
    for (const name of ['library', 'progress', 'stats']) {
      const entry = overrides.get(name);
      assert.ok(entry, `${name} has a field override`);
      assert.strictEqual(entry.fieldPath, 'updatedAt');
      const asc = (entry.indexes || []).some(
        (index) => index.order === 'ASCENDING' && index.queryScope === 'COLLECTION',
      );
      assert.ok(asc, `${name}.updatedAt has an ascending collection index`);
    }
  });
});

describe('everything else stays closed', () => {
  it('denies any other collection', async () => {
    const db = aliceDb();
    await assertFails(setDoc(doc(db, 'catalogue/one-piece'), { title: 'x' }));
    await assertFails(getDoc(doc(db, 'catalogue/one-piece')));
  });
});
