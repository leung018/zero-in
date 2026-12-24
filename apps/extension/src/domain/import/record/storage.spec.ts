import { LocalStorageWrapper } from '@zero-in/shared/infra/storage/local-storage/index'
import { beforeEach, describe } from 'vitest'
import { runImportRecordStorageServiceTests } from './storage-shared-spec'

describe('ImportRecordStorageService', () => {
  let storage = LocalStorageWrapper.createFake()

  beforeEach(() => {
    storage = LocalStorageWrapper.createFake()
  })

  runImportRecordStorageServiceTests(storage)
})
