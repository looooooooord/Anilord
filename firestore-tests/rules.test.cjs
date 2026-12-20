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
      createProfile(
        aliceDb(),
        profile({ username: 'alice1', profileComplete: true }),
      ),
    );
    const db = aliceDb();

    // The first change after registration is allowed and starts the window.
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

    // A second rename inside 7 days is refused, even with a server stamp.
    await assertFails(
      writeBatch(db)
        .set(doc(db, 'usernames/alice3'), {
          uid: 'alice',
          createdAt: serverTimestamp(),
        })
        .update(doc(db, 'users/alice'), {
          username: 'alice3',
          usernameChangedAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );

    // A forged client timestamp is refused too.
    await assertFails(
      writeBatch(db)
        .set(doc(db, 'usernames/alice3'), {
          uid: 'alice',
          createdAt: serverTimestamp(),
        })
        .update(doc(db, 'users/alice'), {
          username: 'alice3',
          usernameChangedAt: Timestamp.fromDate(new Date(0)),
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );

    // Seed a change that happened 8 days ago: the next rename is allowed.
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await updateDoc(doc(context.firestore(), 'users/alice'), {
        usernameChangedAt: Timestamp.fromDate(new Date(Date.now() - 8 * DAY_MS)),
      });
    });
    await assertSucceeds(
      writeBatch(db)
        .set(doc(db, 'usernames/alice3'), {
          uid: 'alice',
          createdAt: serverTimestamp(),
        })
        .update(doc(db, 'users/alice'), {
          username: 'alice3',
          usernameChangedAt: serverTimestamp(),
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );
  });

  it('enforces the one-change-per-24-hours display name cooldown', async () => {
    await assertSucceeds(
      createProfile(aliceDb(), profile({ profileComplete: true })),
    );
    const db = aliceDb();

    // First change after registration is allowed and starts the window.
    await assertSucceeds(
      updateDoc(doc(db, 'users/alice'), {
        displayName: 'Alice A.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );

    // A second change inside 24 hours is refused.
    await assertFails(
      updateDoc(doc(db, 'users/alice'), {
        displayName: 'Alice B.',
        displayNameChangedAt: serverTimestamp(),
        updatedAt: serverTimestamp(),
      }),
    );

    // A client clock stamp cannot bypass the rule.
    await assertFails(
      updateDoc(doc(db, 'users/alice'), {
        displayName: 'Alice B.',
        displayNameChangedAt: Timestamp.fromDate(new Date(0)),
        updatedAt: serverTimestamp(),
      }),
    );

    // 25 hours later the next change is allowed.
    await testEnv.withSecurityRulesDisabled(async (context) => {
      await updateDoc(doc(context.firestore(), 'users/alice'), {
        displayNameChangedAt: Timestamp.fromDate(
          new Date(Date.now() - 25 * 60 * 60 * 1000),
        ),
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

  it('does not count first-time setting during completion as a change', async () => {
    await assertSucceeds(
      createProfile(
        aliceDb(),
        profile({ displayName: '', username: '', profileComplete: false }),
      ),
    );
    const db = aliceDb();
    await assertSucceeds(
      writeBatch(db)
        .set(doc(db, 'usernames/alice1'), {
          uid: 'alice',
          createdAt: serverTimestamp(),
        })
        .update(doc(db, 'users/alice'), {
          displayName: 'Alice',
          username: 'alice1',
          profileComplete: true,
          updatedAt: serverTimestamp(),
        })
        .commit(),
    );
    // No change timestamps were needed for the first-time values.
    await assertSucceeds(getDoc(doc(db, 'users/alice')));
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
  it('accepts a server clock document only with server time', async () => {
    await assertSucceeds(createProfile(aliceDb(), profile()));
    const db = aliceDb();
    await assertSucceeds(
      setDoc(doc(db, 'users/alice/meta/clock'), {
        updatedAt: serverTimestamp(),
      }),
    );
    await assertFails(
      setDoc(doc(db, 'users/alice/meta/clock'), {
        updatedAt: Timestamp.fromDate(new Date()),
      }),
    );
    await assertFails(
      setDoc(doc(bobDb(), 'users/alice/meta/clock'), {
        updatedAt: serverTimestamp(),
      }),
    );
  });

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
