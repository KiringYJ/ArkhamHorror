import { computed, ref, shallowRef } from 'vue'

export const sessionKey = 'room-control-key'

export type Action =
  | 'start'
  | 'build'
  | 'release'
  | 'test'
  | 'share'
  | 'private'
  | 'backup'
  | 'stop'
  | 'restore'
  | 'files'
  | 'exit'

export interface HostState {
  local: string
  up: boolean
  public: string
  shareUnavailable: string | null
  count: number
  busy: Action | ''
  status: string
  error: string
  tested: string
  build: boolean
  ghcrAuth: boolean
  localSource: boolean
  release: boolean
  latest: string[]
  version: string
  schema: string
  log: { time: string; text: string }[]
  project: string
  art: boolean
  translation: { primary: { names: number } } | null
  exiting: boolean
}

class AccessDenied extends Error {}

export function useController(key: string) {
  const state = shallowRef<HostState>()
  const pending = ref(false)
  const offline = ref(false)
  const finished = ref(false)
  const failure = ref('')
  const disabled = computed(
    () => !state.value || !!state.value.busy || pending.value || offline.value || finished.value,
  )
  const gameAvailable = computed(
    () =>
      !!state.value?.up &&
      !['stop', 'restore'].includes(state.value.busy) &&
      !offline.value &&
      !finished.value,
  )
  let poll: AbortController | undefined

  async function request(body?: { action: Action; value: string }, signal?: AbortSignal) {
    const timeout = AbortSignal.timeout(6500)
    const headers = new Headers({ 'X-Host-Key': key })
    if (body) headers.set('Content-Type', 'application/json')
    const res = await fetch(body ? '/action' : '/state', {
      method: body ? 'POST' : 'GET',
      body: JSON.stringify(body),
      headers,
      cache: 'no-store',
      redirect: 'error',
      credentials: 'omit',
      signal: signal ? AbortSignal.any([signal, timeout]) : timeout,
    })
    if (res.status === 403)
      throw new AccessDenied(
        '此分頁沒有管理權限，請在房主電腦重新執行 Start-Host.ps1 或 start-host.sh。',
      )
    const data = await res.json()
    if (!res.ok) throw Error(data.message || '操作未完成，請重試。')
    return data
  }

  async function refresh() {
    if (!pending.value) await readState()
  }

  async function readState() {
    if (finished.value || poll) return
    const current = new AbortController()
    poll = current
    try {
      const data: HostState = await request(undefined, current.signal)
      if (current.signal.aborted) return
      if (offline.value) failure.value = ''
      offline.value = false
      state.value = data
      if (data.exiting) finish()
    } catch (e) {
      if (current.signal.aborted) return
      offline.value = true
      failure.value =
        e instanceof AccessDenied
          ? e.message
          : '控制台已離線。請重新執行 Start-Host.ps1 或 start-host.sh，確認分享狀態。'
    } finally {
      if (current === poll) poll = undefined
    }
  }

  function finish() {
    finished.value = true
    sessionStorage.removeItem(sessionKey)
    poll?.abort()
  }

  async function run(action: Action, value = '') {
    if (disabled.value) return
    // A response from before this action must never restore stale controls.
    poll?.abort()
    poll = undefined
    pending.value = true
    failure.value = ''
    try {
      await request({ action, value })
      if (action === 'exit') finish()
    } catch (e) {
      failure.value = e instanceof Error ? e.message : '操作失敗。'
    } finally {
      // Keep controls locked until the first post-action snapshot arrives.
      await readState()
      pending.value = false
    }
  }

  return { state, disabled, gameAvailable, failure, finished, refresh, run }
}
