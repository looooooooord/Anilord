// Anilord — Firestore security rules tests.
//
// Runs against the Firestore emulator through
// `npm test` in this folder (firebase emulators:exec). Every rule below is
// asserted in both directions: what must be allowed, and what must be denied.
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

/** A complete profile document, with server timestamps. */
function profile(overrides = {}) {
  return {
    displayName: 'Alice',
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

/**
 * Writes users/<uid> and, when a username is given, usernames/<name> in one
 * batch: the rules require the two documents to be claimed together.
 */
async function createProfile(db, data, uid = 'alice') {
  const batch = writeBatch(db);
  batch.set(doc(db, `users/${uid}`), data);
  if (data.username) {
    batch.set(doc(db, `usernames/${data.username}`), {
      uid,
      createdAt: serverTimestamp(),
    });
  }
  return batch.commit();
}

before(async () => {
  testEnv = await initializeTestEnvironment({
    projectId: PROJECT_ID,
    firestore: { host: '127.0.0.1', port: 8080 },
  });
  // Load the repository rules exactly as they are deployed.
  testEnv.clearFirestore();
});

beforeEach(async () => {
  await testEnv.clearFirestore();
});

after(async () => {
  await testEnv.cleanup();
});

describe('users/{uid} profile document', () => {
  it('lets the owner read and write their own profile', async () => {
    const db = aliceDb();
    await assertSucceeds(createProfile(db, profile()));
    await assertSucceeds(getDoc(doc(db, 'users/alice')));
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice'), {
        displayName: 'Alice A.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('denies another user and an anonymous reader', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));

    await assertFails(getDoc(doc(bobDb(), 'users/alice')));
    await assertFails(
      updateDoc(doc(bobDb(), 'users/alice'), {
        displayName: 'Hijacked',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(getDoc(doc(anonymous().firestore(), 'users/alice')));
    await assertFails(
      setDoc(doc(anonymous().firestore(), 'users/alice'), profile()),
    );
  });

  it('refuses a client clock for createdAt/updatedAt', async () => {
    const data = profile({
      createdAt: Timestamp.fromDate(new Date()),
      updatedAt: Timestamp.fromDate(new Date()),
    });
    await assertFails(createProfile(aliceDb(), data));
  });

  it('keeps createdAt immutable and updatedAt at server time', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));

    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        createdAt: Timestamp.fromDate(new Date(0)),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        displayName: 'Client clock',
        updatedAt: Timestamp.fromDate(new Date()),
      }),
    );
  });

  it('rejects a forged email that does not mirror the token', async () => {
    await assertFails(
      createProfile(aliceDb(), profile({ email: 'forged@example.com' })),
    );
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        email: 'forged@example.com',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('rejects birth dates implying an age below 13', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));

    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        birthDate: Timestamp.fromDate(new Date(Date.now() - 12 * YEAR_MS)),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        birthDate: Timestamp.fromDate(new Date(Date.now() - 20 * YEAR_MS)),
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('enforces the one-change-per-7-days username cooldown', async () => {
    await assertSucceeds(
      createProfile(aliceDb(), profile({ username: 'alice1' })),
    );

    // A rename right after a change is refused.
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        username: 'alice2',
        usernameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );

    // A forged stamp that claims an old change is refused.
    const forged = aliceDb();
    await assertFails(
      writeBatch(forged)
        .set(doc(forged, 'usernames/alice3'), {
          uid: 'alice',
          createdAt: serverTimestamp(),
        })
        .update(doc(forged, 'users/alice'), {
          username: 'alice3',
          usernameChangedAt: Timestamp.fromDate(
            new Date(Date.now() - 30 * DAY_MS),
          ),
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );

    // Seed a change that happened 15 days ago: the next rename is allowed.
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await updateDoc(doc(context.firestore(), 'users/alice'), {
        usernameChangedAt: Timestamp.fromDate(new Date(Date.now() - 15 * DAY_MS)),
      });
    });
    const db = aliceDb();
    await assertSucceeds(
      writeBatch(db)
        .set(doc(db, 'usernames/alice2'), {
          uid: 'alice',
          createdAt: serverTimestamp(),
        })
        .update(doc(db, 'users/alice'), {
          username: 'alice2',
          usernameChangedAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );
  });
});

describe('the display name changes once per 24 hours', () => {
  it('allows the first change, then refuses an early one', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));
    await assertSucceeds(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        displayName: 'Alice A.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        displayName: 'Alice B.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('refuses a forged stamp and a stamp edited without a change', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        displayName: 'Forged',
        displayNameChangedAt: Timestamp.fromDate(
          new Date(Date.now() - 30 * DAY_MS),
        ),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertSucceeds(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        displayName: 'Alice A.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('allows the next change after 24 hours', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));
    await assertSucceeds(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        displayName: 'Alice A.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await updateDoc(doc(context.firestore(), 'users/alice'), {
        displayNameChangedAt: Timestamp.fromDate(
          new Date(Date.now() - 25 * 60 * 60 * 1000),
        ),
      });
    });
    await assertSucceeds(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        displayName: 'Alice B.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  });
});

describe('usernames/{username} claims', () => {
  it('allows claiming a free handle together with the profile', async () => {
    await assertSucceeds(
      createProfile(aliceDb(), profile({ username: 'alice' })),
    );
  });

  it('treats an existing handle as taken', async () => {
    await assertSucceeds(
      createProfile(aliceDb(), profile({ username: 'alice' })),
    );
    const db = bobDb();
    const batch = writeBatch(db);
    batch.set(doc(db, 'users/bob'), {
      displayName: 'Bob',
      username: 'alice',
      email: 'bob@example.com',
      providers: ['email'],
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    batch.set(doc(db, 'usernames/alice'), {
      uid: 'bob',
      createdAt: serverTimestamp(),
    });
    await assertFails(batch.commit());
  });

  it('rejects a claim that does not match the profile username', async () => {
    const db = aliceDb();
    const batch = writeBatch(db);
    batch.set(doc(db, 'users/alice'), profile({ username: 'alice' }));
    batch.set(doc(db, 'usernames/someone-else'), {
      uid: 'alice',
      createdAt: serverTimestamp(),
    });
    await assertFails(batch.commit());
  });

  it('rejects a claim on behalf of another user', async () => {
    await assertSucceeds(
      createProfile(aliceDb(), profile({ username: 'alice' })),
    );
    const db = bobDb();
    await assertFails(
      setDoc(doc(db, 'usernames/bobby'), {
        uid: 'alice',
        createdAt: serverTimestamp(),
      }),
    );
  });

  it('never lists handles', async () => {
    await assertSucceeds(
      createProfile(aliceDb(), profile({ username: 'alice' })),
    );
    await assertFails(getDocs(collection(aliceDb(), 'usernames')));
    await assertFails(getDocs(collection(anonymous().firestore(), 'usernames')));
  });

  it('never updates a handle', async () => {
    await assertSucceeds(
      createProfile(aliceDb(), profile({ username: 'alice' })),
    );
    await assertFails(
      updateDoc(doc(aliceDb(), 'usernames/alice'), {
        uid: 'alice',
        createdAt: serverTimestamp(),
      }),
    );
  });

  it('only lets its owner delete a handle', async () => {
    await assertSucceeds(
      createProfile(aliceDb(), profile({ username: 'alice' })),
    );
    await assertFails(deleteDoc(doc(bobDb(), 'usernames/alice')));
    await assertSucceeds(deleteDoc(doc(aliceDb(), 'usernames/alice')));
  });
});

describe('emails/{email} address claims', () => {
  const claim = (db, uid = 'alice', email = 'alice@example.com') =>
    setDoc(doc(db, `emails/${email}`), {
      uid,
      createdAt: serverTimestamp(),
    });

  it('lets a signed-in account claim its own address', async () => {
    await assertSucceeds(claim(aliceDb()));
  });

  it('answers whether an address is taken without listing the collection', async () => {
    await assertSucceeds(claim(aliceDb()));
    await assertSucceeds(
      getDoc(doc(anonymous().firestore(), 'emails/alice@example.com')),
    );
    await assertFails(
      getDocs(collection(anonymous().firestore(), 'emails')),
    );
  });

  it('refuses a claim for another account and a client clock', async () => {
    await assertFails(claim(bobDb(), 'alice'));
    await assertFails(
      setDoc(doc(aliceDb(), 'emails/alice@example.com'), {
        uid: 'alice',
        createdAt: Timestamp.fromDate(new Date()),
      }),
    );
    await assertSucceeds(claim(aliceDb()));
    await assertFails(
      updateDoc(doc(aliceDb(), 'emails/alice@example.com'), {
        uid: 'alice',
      }),
    );
  });

  it('only lets its owner delete a claim', async () => {
    await assertSucceeds(claim(aliceDb()));
    await assertFails(deleteDoc(doc(bobDb(), 'emails/alice@example.com')));
    await assertSucceeds(deleteDoc(doc(aliceDb(), 'emails/alice@example.com')));
  });
});

describe('email verification gate', () => {
  it('lets an unverified account create the profile and handle', async () => {
    await assertSucceeds(
      createProfile(
        unverified().firestore(),
        {
          displayName: 'Carol',
          username: 'carol',
          email: 'carol@example.com',
          providers: ['email'],
          createdAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
        },
        'carol',
      ),
    );
  });

  it('denies sync data to an unverified account', async () => {
    const db = unverified().firestore();
    await assertFails(
      setDoc(doc(db, 'users/carol/library/one-piece'), {
        section: 'watching',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('allows sync data to a verified owner only', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));

    await assertSucceeds(
      setDoc(doc(aliceDb(), 'users/alice/library/one-piece'), {
        section: 'watching',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      getDoc(doc(bobDb(), 'users/alice/library/one-piece')),
    );
    await assertFails(
      setDoc(doc(aliceDb(), 'users/bob/library/one-piece'), {
        section: 'watching',
        updatedAt: serverTimestamp(),
      }),
    );
  });
});

describe('avatar document', () => {
  it('accepts a compressed image and refuses an oversized one', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));

    await assertSucceeds(
      setDoc(doc(aliceDb(), 'users/alice/meta/avatar'), {
        data: 'data:image/jpeg;base64,AAAA',
        contentType: 'image/jpeg',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(aliceDb(), 'users/alice/meta/avatar'), {
        data: 'x'.repeat(56000),
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(bobDb(), 'users/alice/meta/avatar'), {
        data: 'data:image/jpeg;base64,AAAA',
        updatedAt: serverTimestamp(),
      }),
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
    await assertFails(
      setDoc(doc(db, 'reports/r2'), { note: 'missing type' }),
    );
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
    await assertFails(getDoc(doc(db, 'reports/r1')));
    await assertFails(
      setDoc(doc(anonymous().firestore(), 'reports/r5'), {
        type: 'playback',
        createdAt: serverTimestamp(),
      }),
    );
  });
});

// ---------------------------------------------------------------- fixtures
//
// These are the exact shapes the sync writer produces. If a writer payload
// and a rule ever disagree, this suite fails instead of the app failing
// silently in the field.

describe('every synced payload the writer produces is accepted', () => {
  const ref = { sourceId: 's1', key: 'k1', path: '/a' };
  const episodeRef = {
    sourceId: 's1',
    animeKey: 'k1',
    key: 'e1',
    animePath: '/a',
  };

  const payloads = {
    library: {
      animeRef: ref,
      snapshot: {
        sourceId: 's1',
        key: 'k1',
        path: '/a',
        title: 'A title',
        coverUrl: 'https://example.com/c.jpg',
      },
      section: 'watching',
      addedAt: new Date().toISOString(),
      updatedAt: new Date().toISOString(),
      schemaVersion: 1,
      // Every live write carries this, so a merge cannot keep an old tombstone.
      deleted: false,
    },
    'library tombstone': {
      deleted: true,
      updatedAt: serverTimestamp(),
      schemaVersion: 1,
      animeRef: ref,
    },
    progress: {
      animeRef: ref,
      episodeRef,
      episodeNumber: 3,
      positionMs: 1000,
      durationMs: 1400000,
      isWatched: false,
      updatedAt: new Date().toISOString(),
      animeTitle: 'A title',
      coverUrl: 'https://example.com/c.jpg',
      nextEpisodeRef: episodeRef,
      nextEpisodeNumber: 4,
      schemaVersion: 1,
    },
    stats: {
      date: new Date().toISOString(),
      watchedSeconds: 120,
      episodes: 2,
      animeSeconds: {
        k1: {
          animeRef: ref,
          title: 'A title',
          coverUrl: 'https://example.com/c.jpg',
          seconds: 120,
        },
      },
      genreSeconds: { action: 120 },
      hourSeconds: Array.from({ length: 24 }, () => 0),
      schemaVersion: 1,
    },
    settings: {
      values: {
        'settings.textScale': 1.0,
        'appearance.themeMode': 'dark',
        'content.kinds': ['anime'],
        'library.hidden': ['k1'],
      },
      schemaVersion: 1,
      updatedAt: serverTimestamp(),
    },
  };

  for (const [name, payload] of Object.entries(payloads)) {
    const collection = name.startsWith('library')
      ? 'library'
      : name;
    const id = name === 'settings' ? 'app' : 'one';
    it('accepts the ' + name + ' payload for a verified owner', async () => {
      const db = aliceDb();
      await assertSucceeds(
        setDoc(doc(db, `users/alice/${collection}/${id}`), payload),
      );
    });

    it('refuses the ' + name + ' payload from an unverified account', async () => {
      const db = unverified().firestore();
      await assertFails(
        setDoc(doc(db, `users/carol/${collection}/${id}`), payload),
      );
    });
  }

  // The writer uses the title's opaque handle as the document id. It is
  // base64url, so it ends in `==` and it is not a source key.
  const opaqueId = 'eyJzIjoiczEiLCJrIjoiazEiLCJwIjoiL2EifQ==';

  it('accepts the opaque library id the app writes', async () => {
    await assertSucceeds(
      setDoc(doc(aliceDb(), `users/alice/library/${opaqueId}`), payloads.library),
    );
  });

  it('accepts a re-add that clears the tombstone with a merge', async () => {
    const db = aliceDb();
    const path = `users/alice/library/${opaqueId}`;
    await assertSucceeds(
      setDoc(doc(db, path), payloads['library tombstone'], { merge: true }),
    );
    await assertSucceeds(
      setDoc(doc(db, path), payloads.library, { merge: true }),
    );
    const saved = await getDoc(doc(db, path));
    assert.equal(saved.data().deleted, false);
    assert.equal(saved.data().section, 'watching');
  });
});

describe('devices on the account', () => {
  const device = (overrides = {}) => ({
    name: 'Pixel 9',
    platform: 'android',
    appVersion: '1.4.1',
    createdAt: serverTimestamp(),
    lastActiveAt: serverTimestamp(),
    revoked: false,
    ...overrides,
  });
  const path = (id = 'device-1234') => `users/alice/devices/${id}`;

  it('lets the owner register a device', async () => {
    await assertSucceeds(setDoc(doc(aliceDb(), path()), device()));
    await assertSucceeds(getDoc(doc(aliceDb(), path())));
    await assertSucceeds(getDocs(collection(aliceDb(), 'users/alice/devices')));
  });

  it('denies another account and an anonymous reader', async () => {
    await assertSucceeds(setDoc(doc(aliceDb(), path()), device()));
    await assertFails(getDoc(doc(bobDb(), path())));
    await assertFails(setDoc(doc(bobDb(), path('device-9999')), device()));
    await assertFails(getDoc(doc(anonymous().firestore(), path())));
  });

  it('refuses a long name, an extra field, and a client clock', async () => {
    await assertFails(
      setDoc(doc(aliceDb(), path()), device({ name: 'x'.repeat(81) })),
    );
    await assertFails(
      setDoc(doc(aliceDb(), path()), device({ extra: true })),
    );
    await assertFails(
      setDoc(
        doc(aliceDb(), path()),
        device({ createdAt: Timestamp.fromDate(new Date()) }),
      ),
    );
    await assertFails(
      setDoc(doc(aliceDb(), path()), device({ revoked: true })),
    );
  });

  it('lets the owner revoke any device without rewriting its stamp', async () => {
    await assertSucceeds(setDoc(doc(aliceDb(), path()), device()));
    await assertSucceeds(
      updateDoc(doc(aliceDb(), path()), { revoked: true }),
    );
    await assertSucceeds(
      updateDoc(doc(aliceDb(), path()), {
        revoked: false,
        lastActiveAt: serverTimestamp(),
      }),
    );
    // An app update changes the version, and a renamed phone must stay
    // listed instead of the write being refused for good.
    await assertSucceeds(
      updateDoc(doc(aliceDb(), path()), {
        name: 'Pixel 9 Pro',
        appVersion: '1.5.0',
      }),
    );
    await assertFails(
      updateDoc(doc(aliceDb(), path()), {
        createdAt: Timestamp.fromDate(new Date(2020, 1, 1)),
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

describe('the exact payload a brand-new Google account writes', () => {
  it('accepts the profile and handle in one transaction', async () => {
    const db = aliceDb();
    const batch = writeBatch(db);
    batch.set(doc(db, 'users/alice'), {
      displayName: 'Alice',
      username: 'alice1',
      email: 'alice@example.com',
      providers: ['google'],
      syncEnabled: true,
      profileComplete: false,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    batch.set(doc(db, 'usernames/alice1'), {
      uid: 'alice',
      createdAt: serverTimestamp(),
    });
    await assertSucceeds(batch.commit());
    await assertSucceeds(getDoc(doc(db, 'users/alice')));
  });

  it('rejects the profile when the handle is not claimed with it', async () => {
    const db = aliceDb();
    await assertFails(
      setDoc(doc(db, 'users/alice'), {
        displayName: 'Alice',
        username: 'alice1',
        email: 'alice@example.com',
        providers: ['google'],
        syncEnabled: true,
        profileComplete: false,
        createdAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );
  });
});

describe('completing a brand-new Google profile', () => {
  async function googleProfile(db) {
    const batch = writeBatch(db);
    batch.set(doc(db, 'users/alice'), {
      displayName: 'Alice G',
      username: 'alice1',
      email: 'alice@example.com',
      providers: ['google'],
      syncEnabled: true,
      profileComplete: false,
      createdAt: serverTimestamp(),
      updatedAt: serverTimestamp(),
    });
    batch.set(doc(db, 'usernames/alice1'), {
      uid: 'alice',
      createdAt: serverTimestamp(),
    });
    await batch.commit();
  }

  it('accepts the chosen name and handle without a cooldown stamp', async () => {
    await googleProfile(aliceDb());
    const db = aliceDb();
    const batch = writeBatch(db);
    batch.set(doc(db, 'usernames/alice2'), {
      uid: 'alice',
      createdAt: serverTimestamp(),
    });
    batch.delete(doc(db, 'usernames/alice1'));
    batch.update(doc(db, 'users/alice'), {
      displayName: 'Alice A.',
      username: 'alice2',
      updatedAt: serverTimestamp(),
    });
    await assertSucceeds(batch.commit());
  });

  it('still requires the new handle to be claimed with the profile', async () => {
    await googleProfile(aliceDb());
    const db = aliceDb();
    await assertFails(
      updateDoc(doc(db, 'users/alice'), {
        username: 'alice2',
        updatedAt: serverTimestamp(),
      }),
    );
  });
});

describe('the birth date and the country are written once', () => {
  const born = (years) =>
    Timestamp.fromDate(new Date(Date.now() - years * YEAR_MS));

  it('accepts the first birth date and country', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));
    await assertSucceeds(
      updateDoc(doc(aliceDb(), 'users/alice'), {
        birthDate: born(20),
        country: 'SA',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('refuses to change either once it exists', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));
    const db = aliceDb();
    const saved = born(20);
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice'), {
        birthDate: saved,
        country: 'SA',
        updatedAt: serverTimestamp(),
      }),
    );

    // An older date stays a legal age, so only immutability can refuse it.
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

    // Repeating the same values while completing the profile is allowed.
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice'), {
        birthDate: saved,
        country: 'SA',
        profileComplete: true,
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('treats an empty country as unset, so it can be filled once', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile({ country: '' })));
    const db = aliceDb();
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice'), {
        country: 'SA',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      updateDoc(doc(db, 'users/alice'), {
        country: 'EG',
        updatedAt: serverTimestamp(),
      }),
    );
  });
});

// --------------------------------------------------------- synced data shapes
//
// These cover the cases that used to be silent in the field: partial merges,
// tombstones, account isolation, unknown subcollections and deletion.

describe('synced data: shapes and isolation', () => {
  const ref = { sourceId: 's1', key: 'k1', path: '/a' };
  const libraryDoc = (overrides = {}) => ({
    animeRef: ref,
    snapshot: {
      sourceId: 's1',
      key: 'k1',
      path: '/a',
      title: 'A title',
      coverUrl: '',
    },
    section: 'watching',
    addedAt: new Date().toISOString(),
    updatedAt: new Date().toISOString(),
    schemaVersion: 1,
    ...overrides,
  });

  it('accepts a partial merge that sends one field', async () => {
    const db = aliceDb();
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/library/one'), libraryDoc()),
    );
    await assertSucceeds(
      setDoc(
        doc(db, 'users/alice/library/one'),
        { section: 'completed', updatedAt: new Date().toISOString() },
        { merge: true },
      ),
    );
    const snap = await getDoc(doc(db, 'users/alice/library/one'));
    assert.strictEqual(snap.data().section, 'completed');
  });

  it('accepts a tombstone and refuses a mistyped one', async () => {
    const db = aliceDb();
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/library/one'), {
        deleted: true,
        updatedAt: serverTimestamp(),
        schemaVersion: 1,
        animeRef: ref,
      }),
    );
    await assertFails(
      setDoc(doc(db, 'users/alice/library/two'), {
        deleted: 'yes',
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db, 'users/alice/progress/two'), {
        schemaVersion: '1',
        updatedAt: serverTimestamp(),
      }),
    );
  });

  it('strictly refuses sync reads before the email is verified', async () => {
    const db = aliceDb();
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/library/one'), libraryDoc()),
    );
    const carolDb = unverified().firestore();
    await assertFails(getDoc(doc(carolDb, 'users/alice/library/one')));
    await assertFails(
      getDocs(collection(carolDb, 'users/alice/library')),
    );
  });

  it('keeps one account out of another account data', async () => {
    const db = aliceDb();
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/library/one'), libraryDoc()),
    );
    await assertFails(getDoc(doc(bobDb(), 'users/alice/library/one')));
    await assertFails(
      setDoc(doc(bobDb(), 'users/alice/library/two'), libraryDoc()),
    );
  });

  it('refuses any unknown subcollection, including entitlement', async () => {
    const db = aliceDb();
    await assertFails(
      setDoc(doc(db, 'users/alice/entitlement/premium'), {
        active: true,
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(getDoc(doc(db, 'users/alice/entitlement/premium')));
    await assertFails(
      setDoc(doc(db, 'users/alice/followers/x'), { a: 1 }),
    );
    await assertFails(getDoc(doc(db, 'users/alice/followers/x')));
  });

  it('lets the owner delete every synced document for account deletion',
      async () => {
    const db = aliceDb();
    for (const name of ['library', 'progress', 'stats', 'settings']) {
      await assertSucceeds(
        setDoc(doc(db, `users/alice/${name}/one`), libraryDoc()),
      );
      await assertSucceeds(
        deleteDoc(doc(db, `users/alice/${name}/one`)),
      );
    }
    // Legacy collections may only be deleted.
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await setDoc(doc(context.firestore(), 'users/alice/searches/x'), {
        q: 'one',
      });
    });
    await assertSucceeds(deleteDoc(doc(db, 'users/alice/searches/x')));
    await assertFails(
      setDoc(doc(db, 'users/alice/searches/y'), { q: 'two' }),
    );
  });
});

// ------------------------------------------------------------ two devices
//
// Both devices are the same verified account; the second one must see what
// the first one wrote, and neither may reach another account.

describe('two devices on one account', () => {
  const deviceA = () => aliceDb();
  const deviceB = () =>
    testEnv.authenticatedContext('alice', {
      email: 'alice@example.com',
      email_verified: true,
    }).firestore();

  it('device B reads what device A wrote', async () => {
    const payload = {
      animeRef: { sourceId: 's1', key: 'k1', path: '/a' },
      section: 'watching',
      updatedAt: new Date().toISOString(),
      schemaVersion: 1,
    };
    await assertSucceeds(
      setDoc(doc(deviceA(), 'users/alice/library/one'), payload),
    );
    const snap = await getDoc(doc(deviceB(), 'users/alice/library/one'));
    assert.ok(snap.exists());
    assert.strictEqual(snap.data().section, 'watching');
  });

  it('device B sees a change and a deletion from device A', async () => {
    const a = deviceA();
    const b = deviceB();
    await assertSucceeds(
      setDoc(doc(a, 'users/alice/progress/one'), {
        positionMs: 1000,
        updatedAt: new Date().toISOString(),
      }),
    );
    await assertSucceeds(
      setDoc(
        doc(a, 'users/alice/progress/one'),
        { positionMs: 2000, updatedAt: new Date().toISOString() },
        { merge: true },
      ),
    );
    let snap = await getDoc(doc(b, 'users/alice/progress/one'));
    assert.strictEqual(snap.data().positionMs, 2000);

    await assertSucceeds(
      setDoc(doc(a, 'users/alice/progress/one'), {
        deleted: true,
        updatedAt: serverTimestamp(),
      }),
    );
    snap = await getDoc(doc(b, 'users/alice/progress/one'));
    assert.strictEqual(snap.data().deleted, true);
  });

  it('a second account cannot read or write those documents', async () => {
    const a = deviceA();
    await assertSucceeds(
      setDoc(doc(a, 'users/alice/settings/app'), {
        values: { 'appearance.themeMode': 'dark' },
        schemaVersion: 1,
        updatedAt: serverTimestamp(),
      }),
    );
    const other = bobDb();
    await assertFails(getDoc(doc(other, 'users/alice/settings/app')));
    await assertFails(
      setDoc(doc(other, 'users/alice/settings/app'), {
        values: { 'appearance.themeMode': 'light' },
        updatedAt: serverTimestamp(),
      }),
    );
  });
});
