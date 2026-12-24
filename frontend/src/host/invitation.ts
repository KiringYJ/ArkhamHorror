import { computed, ref, watch } from 'vue'
import type { HostState } from './controller'

export function invitation(raw: string, local: string, external: string) {
  if (!external || !/^https:\/\/[a-z0-9-]+\.trycloudflare\.com$/.test(external))
    throw Error('外部連線尚未就緒。')
  if (!raw.trim()) return external + '/'
  let parsed
  try {
    parsed = new URL(raw.trim())
  } catch {
    throw Error('請貼上大廳裡的完整邀請連結。')
  }
  const known = [local, local.replace('127.0.0.1', 'localhost'), external]
  if (
    !known.includes(parsed.origin) ||
    parsed.username ||
    parsed.password ||
    parsed.search ||
    !['/', '//'].includes(parsed.pathname)
  ) {
    throw Error('請使用這台主機目前的大廳邀請連結。')
  }
  const uuid = '[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}'
  const pattern = new RegExp(
    '^#/games/' + uuid + '/(?:join|claim-seat)(?:[?]event=' + uuid + ')?$',
    'i',
  )
  if (!pattern.test(parsed.hash)) throw Error('請按遊戲大廳的「複製」取得加入或認領連結。')
  return external + '/' + parsed.hash
}

export function useInvitation(getState: () => HostState | undefined) {
  const emails = ref('')
  const invite = ref('')
  const copied = ref('')
  watch(
    () => getState()?.public,
    (url) => {
      if (url) emails.value = ''
      invite.value = ''
    },
  )
  const link = computed(() => {
    const state = getState()
    if (!state?.public) return { url: '', hint: '' }
    try {
      return {
        url: invitation(invite.value, state.local, state.public),
        hint: invite.value.trim() ? '這桌的邀請網址' : '遊戲首頁網址，供註冊或續玩',
      }
    } catch (e) {
      return { url: '', hint: e instanceof Error ? e.message : '請檢查邀請連結。' }
    }
  })
  watch(
    () => link.value.url,
    () => {
      copied.value = ''
    },
  )
  async function copy(result: HTMLInputElement | null) {
    const { url } = link.value
    if (!url) return
    try {
      await navigator.clipboard.writeText(url)
      if (link.value.url === url)
        copied.value = invite.value.trim()
          ? '已複製房間邀請。若驗證後停在首頁，請再開一次同一連結。'
          : '已複製遊戲首頁網址。新玩家入座請另傳這桌的邀請。'
    } catch {
      if (link.value.url !== url) return
      result?.select()
      copied.value = '已選取網址，請按 Ctrl + C 複製。'
    }
  }
  return { emails, invite, link, copied, copy }
}
