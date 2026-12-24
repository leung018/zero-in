import { beforeEach, describe } from 'vitest'
import { signInAndGetFirestoreAppStorage } from '../../../test-utils/firestore'
import { ImportRecordStorageService } from './storage'
import { runImportRecordStorageServiceTests } from './storage-shared-spec'

describe('ImportRecordStorageService', async () => {
  const firestoreStorage = await signInAndGetFirestoreAppStorage()

  beforeEach(async () => {
    return firestoreStorage.delete(ImportRecordStorageService.STORAGE_KEY)
  })

  runImportRecordStorageServiceTests(firestoreStorage)
})
