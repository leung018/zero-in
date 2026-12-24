import { StorageInterface } from '@zero-in/shared/infra/storage/interface'
import { expect, it } from 'vitest'
import { ImportRecord, ImportStatus, newEmptyImportRecord } from '.'
import { ImportRecordStorageService } from './storage'

export function runImportRecordStorageServiceTests(storage: StorageInterface) {
  it('should get the empty import record by default', async () => {
    const service = new ImportRecordStorageService(storage)
    expect(await service.get()).toStrictEqual(newEmptyImportRecord())
  })

  it('should save and get the import record', async () => {
    const service = new ImportRecordStorageService(storage)
    const importRecord: ImportRecord = { status: ImportStatus.IMPORTED }
    await service.save(importRecord)
    expect(await service.get()).toStrictEqual(importRecord)
  })
}
