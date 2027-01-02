import { beforeEach, expect, it } from 'vitest'
import { RemoteStorage } from './interface'
import { StorageKey } from './key'

// Firestore rules only allow writing known keys.
const KEY_1: StorageKey = 'timerConfig'
const KEY_2: StorageKey = 'timerState'

/**
 * Shared contract test suite for RemoteStorage implementations.
 * Run against FakeRemoteStorage (unit) and FirestoreStorage (integration)
 * to guarantee both behave identically.
 */
export function testRemoteStorageContract(createStorage: () => Promise<RemoteStorage>) {
  let storage: RemoteStorage

  beforeEach(async () => {
    storage = await createStorage()
    for (const key of await storage.getKeys()) {
      await storage.delete(key)
    }
  })

  it('should be able to get and set data', async () => {
    await storage.set(KEY_1, { data: 'test_data' })
    expect(await storage.get(KEY_1)).toStrictEqual({ data: 'test_data' })
  })

  it.each([
    ['boolean', true],
    ['number', 1],
    ['string', 'test'],
    ['null', null],
    ['array', ['test']]
  ])('should reject setting a non-object value: %s', async (_, value) => {
    await expect(storage.set(KEY_1, value)).rejects.toThrow()
  })

  it('should be able to listen for data changes', async () => {
    const dataList: any[] = []
    await storage.onChange(KEY_1, (data) => {
      dataList.push(data)
    })
    await storage.set(KEY_1, { data: 'test_data' })
    expect(dataList).toStrictEqual([{ data: 'test_data' }])
  })

  it('should onChange listen to data only if match the key', async () => {
    const dataList: any[] = []
    await storage.onChange(KEY_1, (data) => {
      dataList.push(data)
    })
    await storage.set(KEY_2, { data: 'test_data' })
    expect(dataList).toStrictEqual([])
  })

  it('should return keys of set items', async () => {
    await storage.set(KEY_1, { value: 1 })
    await storage.set(KEY_2, { value: 2 })
    expect((await storage.getKeys()).sort()).toStrictEqual([KEY_1, KEY_2])
  })

  it('should be able to delete data', async () => {
    await storage.set(KEY_1, { value: 1 })
    await storage.set(KEY_2, { value: 2 })
    await storage.delete(KEY_1)
    expect(await storage.getKeys()).toStrictEqual([KEY_2])
    expect(await storage.get(KEY_1)).toBeUndefined()
  })

  it('should able to unsubscribe from onChange', async () => {
    const dataList1: any[] = []
    const unsubscribe1 = await storage.onChange(KEY_1, (data) => {
      dataList1.push(data)
    })

    const dataList2: any[] = []
    const unsubscribe2 = await storage.onChange(KEY_1, (data) => {
      dataList2.push(data)
    })

    await unsubscribe1()
    await storage.set(KEY_1, { data: 'test_data' })

    expect(dataList1).toStrictEqual([])
    expect(dataList2).toStrictEqual([{ data: 'test_data' }])

    await unsubscribe2()
    await storage.set(KEY_1, { data: 'test_data2' })
    expect(dataList2).toStrictEqual([{ data: 'test_data' }])
  })
}
