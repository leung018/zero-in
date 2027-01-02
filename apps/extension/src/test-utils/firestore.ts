import { FirebaseServices } from '../infra/firebase/services'

// Vitest loads this module once per test file, so each file gets its own user.
// Otherwise files running in parallel would overwrite each other's data.
const testUserId = crypto.randomUUID()

async function signInAsTestUser(): Promise<void> {
  await FirebaseServices.signInWithToken(
    JSON.stringify({
      sub: testUserId,
      email: `${testUserId}@example.com`,
      email_verified: true
    })
  )
}

/**
 * Sign in with test credentials and return a new FirestoreAppStorage instance.
 * Noted that only when env VITE_USE_FIREBASE_EMULATOR enabled, this function will work.
 */
export async function signInAndGetFirestoreAppStorage() {
  await signInAsTestUser()
  return FirebaseServices.getFirestoreAppStorage()
}

export async function signInAndGetFirestoreTokenStorage() {
  await signInAsTestUser()
  return FirebaseServices.getFirestoreTokenStorage()
}
