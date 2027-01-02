import { describe } from 'vitest'
import { FakeRemoteStorage } from '../storage/fake'
import { runMobileSyncNotifierTests } from './mobile-sync-notifier-shared-spec'

describe('MobileSyncNotifier', () => {
  runMobileSyncNotifierTests(async () => FakeRemoteStorage.create())
})
