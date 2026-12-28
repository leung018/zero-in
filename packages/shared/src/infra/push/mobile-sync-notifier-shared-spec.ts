import { beforeEach, expect, it } from 'vitest'
import { RemoteStorage } from '../storage/interface'
import { ExpoPushClient, FakeExpoPushClient } from './expo-push-client'
import { MobileSyncNotifier } from './mobile-sync-notifier'

const TOKEN_1 = 'ExponentPushToken[aaaaaaaaaaaaaaaaaaaaaa]'
const TOKEN_2 = 'ExponentPushToken[bbbbbbbbbbbbbbbbbbbbbb]'

export function runMobileSyncNotifierTests(createTokenStorage: () => Promise<RemoteStorage>) {
  let tokenStorage: RemoteStorage

  beforeEach(async () => {
    tokenStorage = await createTokenStorage()
    for (const token of await tokenStorage.getKeys()) {
      await tokenStorage.delete(token)
    }
  })

  function createNotifier({ pushClient }: { pushClient: ExpoPushClient }): MobileSyncNotifier {
    return MobileSyncNotifier.createFake({ getTokenStorage: async () => tokenStorage, pushClient })
  }

  it('register then unregister then notify does not push', async () => {
    const pushClient = new FakeExpoPushClient()
    const notifier = createNotifier({ pushClient })

    await notifier.register(TOKEN_1)
    await notifier.unregister(TOKEN_1)
    await notifier.notify()

    expect(pushClient.sentTokensCalls).toEqual([])
  })

  it('register then notify sends token to push client', async () => {
    const pushClient = new FakeExpoPushClient()
    const notifier = createNotifier({ pushClient })

    await notifier.register(TOKEN_1)
    await notifier.notify()

    expect(pushClient.sentTokensCalls).toEqual([[TOKEN_1]])
  })

  it('notify rejects when push client throws', async () => {
    const pushClient = new FakeExpoPushClient()
    pushClient.sendError = new Error('network down')
    const notifier = createNotifier({ pushClient })

    await notifier.register(TOKEN_1)

    await expect(notifier.notify()).rejects.toThrow('network down')
  })

  it('notify auto-unregisters DeviceNotRegistered tokens so they are skipped on next notify', async () => {
    const pushClient = new FakeExpoPushClient()
    pushClient.deviceNotRegisteredTokens = [TOKEN_2]
    const notifier = createNotifier({ pushClient })

    await notifier.register(TOKEN_1)
    await notifier.register(TOKEN_2)
    await notifier.notify()
    await notifier.notify()

    expect(pushClient.sentTokensCalls).toEqual([[TOKEN_1, TOKEN_2], [TOKEN_1]])
  })

  it('notify sends the platform each token was registered with', async () => {
    const pushClient = new FakeExpoPushClient()
    const notifier = createNotifier({ pushClient })

    await notifier.register(TOKEN_1, 'ios')
    await notifier.register(TOKEN_2, 'android')
    await notifier.notify()

    expect(pushClient.sentTargetsCalls).toEqual([
      [
        { token: TOKEN_1, platform: 'ios' },
        { token: TOKEN_2, platform: 'android' }
      ]
    ])
  })

  it('notify sends all registered tokens', async () => {
    const pushClient = new FakeExpoPushClient()
    const notifier = createNotifier({ pushClient })

    await notifier.register(TOKEN_1)
    await notifier.register(TOKEN_2)
    await notifier.notify()

    expect(pushClient.sentTokensCalls).toEqual([[TOKEN_1, TOKEN_2]])
  })
}
