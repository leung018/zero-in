import { runMobileSyncNotifierTests } from '@zero-in/shared/infra/push/mobile-sync-notifier-shared-spec'
import { describe } from 'vitest'
import { signInAndGetFirestoreTokenStorage } from '../../test-utils/firestore'

describe('MobileSyncNotifier with Firestore', () => {
  runMobileSyncNotifierTests(signInAndGetFirestoreTokenStorage)
})
