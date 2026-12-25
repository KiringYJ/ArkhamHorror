<script setup lang="ts">
import { computed, onMounted, onUnmounted, ref, watch } from 'vue'
import HostGuide from './HostGuide.vue'
import type { useController } from './controller'
import { useInvitation } from './invitation'

const props = defineProps<{ controller: ReturnType<typeof useController> }>()
const { state, disabled, gameAvailable, failure, finished, refresh, run } = props.controller
const sharingEnabled = computed(() => state.value?.shareUnavailable === null)
const { emails, invite, link, copied, copy } = useInvitation(() => state.value)
const result = ref<HTMLInputElement | null>(null)
const guide = ref<InstanceType<typeof HostGuide>>()
const confirmation = ref<HTMLDialogElement>()
const selected = ref('')
const registryDenied = computed(() => {
  const data = state.value
  return !finished.value && data?.build && !data.up && !data.busy && data.ghcrAuth
})
const loginCommand = 'docker login ghcr.io'
const loginHint = ref('')
watch(registryDenied, () => {
  loginHint.value = ''
})
async function copyLogin() {
  try {
    await navigator.clipboard.writeText(loginCommand)
    loginHint.value = '已複製指令，請貼到終端機執行。'
  } catch {
    loginHint.value = '請手動選取並複製上方指令。'
  }
}
watch(
  () => state.value?.latest,
  (files) => {
    if (!files?.includes(selected.value)) selected.value = files?.[0] ?? ''
  },
)
const status = computed(() => {
  if (finished.value) return '已關閉'
  const data = state.value
  if (!data) return '連線中'
  return data.public ? '開放邀請' : data.up ? '本機執行中' : data.busy ? '準備中' : '尚未開房'
})
function timeName(name: string) {
  const m = name.match(/^arkham_(\d{4})(\d\d)(\d\d)_(\d\d)(\d\d)(\d\d)_/)
  return m ? m[1] + '/' + m[2] + '/' + m[3] + ' ' + m[4] + ':' + m[5] + ':' + m[6] : ''
}

const prompts = {
  private: ['停止分享？', '所有遠端玩家會中斷連線。重新開放時會取得新網址。'],
  test: [
    '測試三人房間？',
    '另開一組臨時服務，建立三個測試帳號並檢查座位、連線與備份還原。測試會多用一些記憶體，只檢查本機。',
  ],
  build: [
    '從原始碼建置？',
    '首次建置可能需要數十 GB 磁碟、數小時與大量記憶體。請保持啟動視窗開啟。',
  ],
  release: ['改用已發佈版本？', '啟動前會先檢查已套用的資料庫更新。'],
  stop: [
    '備份並關房？',
    '請先等所有玩家停止操作。會先中斷外部連線，暫停遊戲，完成備份後停止資料庫。',
  ],
  restore: ['切換到之前的進度？', '會先備份目前狀態，原資料庫也會保留。請先關閉遊戲分頁。'],
}
type ConfirmAction = keyof typeof prompts
const question = ref<{ action: ConfirmAction; detail: string; value: string }>()
function ask(action: ConfirmAction) {
  const value = action === 'restore' ? selected.value : ''
  let detail = prompts[action][1]
  if (action === 'build') {
    const source = state.value?.localSource
      ? 'Docker 會使用這個 Git 專案目前的原始碼，包含尚未提交的修改。'
      : 'Docker 會使用 KiringYJ 專案 main 分支目前的原始碼。'
    detail = source + detail
  }
  if (action === 'restore') detail = '即將還原 ' + timeName(value) + ' 的所有帳號和戰役。' + detail
  question.value = { action, detail, value }
  confirmation.value?.showModal()
}
function accept() {
  confirmation.value?.close()
  if (question.value) void run(question.value.action, question.value.value)
}
let timer: number
onMounted(() => {
  void refresh()
  timer = window.setInterval(refresh, 1200)
})
onUnmounted(() => window.clearInterval(timer))
</script>
<template>
  <svg class="defs" xmlns="http://www.w3.org/2000/svg" aria-hidden="true">
    <symbol id="arrow" viewBox="0 0 24 24"><path d="M4 12h16m-7-7 7 7-7 7" /></symbol>
    <symbol id="launch" viewBox="0 0 24 24">
      <path d="M14 4h6v6M10 14 20 4M9 5H4v15h15v-5" />
    </symbol>
    <symbol id="mail" viewBox="0 0 24 24">
      <rect x="2" y="5" width="20" height="14" rx="2" />
      <path d="m3 6 9 7 9-7" />
    </symbol>
    <symbol id="lock" viewBox="0 0 24 24">
      <rect x="5" y="10" width="14" height="11" rx="2" />
      <path d="M8 10V7a4 4 0 1 1 8 0v3m-4 4v3" />
    </symbol>
    <symbol id="archive" viewBox="0 0 24 24"><path d="M4 9h16v11H4zM2 4h20v5H2zm8 9h4" /></symbol>
    <symbol id="people" viewBox="0 0 24 24">
      <circle cx="9" cy="8" r="3" />
      <path d="M2 20v-2a7 6 0 0 1 14 0v2M16 5a3 3 0 0 1 0 6m2 3q4 1 4 6" />
    </symbol>
    <symbol id="copyIcon" viewBox="0 0 24 24">
      <rect x="8" y="8" width="13" height="13" rx="2" />
      <path d="M16 5V3H3v13h2" />
    </symbol>
    <symbol id="power" viewBox="0 0 24 24"><path d="M12 2v10m6-7a9 9 0 1 1-12 0" /></symbol>
    <symbol id="caret" viewBox="0 0 24 24"><path d="m6 9 6 6 6-6" /></symbol>
  </svg>
  <main>
    <header>
      <div class="brand">
        <img src="/mark.svg" width="43" height="43" alt="" />
        <div><strong>ARKHAM HORROR</strong><small>THE CARD GAME</small></div>
      </div>
      <div class="bar">
        <span
          ><svg><use href="#lock" /></svg>本機管理</span
        ><button class="link" id="help" @click="guide?.open()">開房說明</button>
      </div>
    </header>
    <div id="lost" class="warning" role="alert" v-if="failure">{{ failure }}</div>
    <section class="intro">
      <div class="dial" aria-hidden="true">
        <div></div>
        <i></i><b></b>
      </div>
      <div class="title">
        <h1>房主控制台</h1>
        <span class="status" id="badge" :class="{ active: state?.up }">{{ status }}</span>
      </div>
      <p>你在這台電腦開房，朋友用瀏覽器加入。整桌最多四人。</p>
    </section>
    <div
      class="notice"
      id="notice"
      :class="{ error: state?.error, working: state?.busy && !state.error }"
      role="status"
    >
      <i></i>
      <div>
        <span id="message">{{
          finished
            ? '已關閉控制台，可以關閉此分頁。'
            : state?.error || state?.status || '正在讀取本機狀態…'
        }}</span>
        <div id="registry" v-if="registryDenied">
          <p>
            你可以直接從原始碼建置，無需登入 GHCR。若要下載私人映像，即使已登入 Docker
            Desktop，仍需另外登入 GHCR。
          </p>
          <div class="line wrap">
            <code>{{ loginCommand }}</code>
            <button id="copyLogin" class="link" :disabled="disabled" @click="copyLogin">
              <svg><use href="#copyIcon" /></svg>複製登入指令
            </button>
          </div>
          <p v-if="loginHint">{{ loginHint }}</p>
          <p>
            在終端機執行上方指令，輸入有權讀取映像的 GitHub 帳號。看到
            <code>Password:</code> 時，貼上自己已有且具備
            <code>read:packages</code> 權限的個人存取權杖（classic）。
          </p>
        </div>
        <div id="trouble" v-else-if="state?.error.includes('Docker')">
          <a href="https://docs.docker.com/get-started/get-docker/" target="_blank" rel="noreferrer"
            >Docker 安裝頁 ↗</a
          >
        </div>
        <div id="compile" class="line wrap" v-if="state?.build && !state.up && !state.busy">
          <button id="build" :disabled="disabled" @click="ask('build')" class="subtle">
            {{ state.localSource ? '從本機原始碼建置' : '從 main 原始碼建置' }}
          </button>
          <button
            v-if="registryDenied"
            id="retryDownload"
            class="primary subtle"
            :disabled="disabled"
            @click="state.release ? ask('release') : run('start')"
          >
            登入後重試下載
          </button>
        </div>
        <div
          id="releaseChoice"
          v-if="state?.release && !state.up && !state.busy && !registryDenied"
        >
          <button id="release" :disabled="disabled" @click="ask('release')" class="subtle">
            改用已發佈版本
          </button>
        </div>
      </div>
    </div>
    <div class="grid" id="controls">
      <section class="card">
        <div class="kicker">01 <i></i> 開房</div>
        <h2>本機遊戲</h2>
        <div id="off" v-if="!state?.up">
          <p>
            啟動已發佈版本時，會用 Docker 的 GHCR 登入資訊檢查 main 的遊戲與資料庫映像。
            無法取得完整新版時，會嘗試使用上次驗證成功的本機快取。首次啟動會編譯繁中網頁。
          </p>
          <button class="primary full" id="start" :disabled="disabled" @click="run('start')">
            <svg><use href="#power" /></svg>啟動遊戲
          </button>
          <p class="fine">
            只需房主安裝
            <a
              href="https://docs.docker.com/get-started/get-docker/"
              target="_blank"
              rel="noreferrer"
              >Docker ↗</a
            >。請保持啟動視窗開啟，避免電腦進入睡眠。
          </p>
        </div>
        <div v-else id="on">
          <p id="gameNote">
            {{
              state.translation
                ? '繁中版已就緒。核心至第四循環共 ' +
                  state.translation.primary.names.toLocaleString('zh-TW') +
                  ' 個卡號。首次遊玩請先註冊。'
                : '尚未確認繁中卡表。若正在使用舊版，請先備份並關房，再啟動遊戲。'
            }}
          </p>
          <div class="line">
            <a
              class="button primary grow"
              id="open"
              :aria-disabled="!gameAvailable"
              :href="gameAvailable ? state.local + '/' : undefined"
              target="_blank"
              rel="noreferrer"
              >開啟遊戲<svg><use href="#launch" /></svg
            ></a>
            <a
              class="button"
              target="_blank"
              rel="noreferrer"
              id="new"
              :aria-disabled="!gameAvailable"
              :href="gameAvailable ? state.local + '/#/new-game' : undefined"
              >新遊戲</a
            >
          </div>
          <p class="fine">
            選好總人數，按「與好友一起」，進入大廳後複製邀請連結。將滑鼠移到卡牌上或長按，就能查看卡文。
          </p>
          <p class="fine">
            <a
              id="starter"
              :aria-disabled="!gameAvailable"
              :href="gameAvailable ? state.local + '/try-decks/' : undefined"
              target="_blank"
              rel="noreferrer"
              >下載核心試玩牌組 ↗</a
            >
            每人選一位不同調查員。
          </p>
          <div class="line tools">
            <button
              id="test"
              :title="state.public ? '請先停止分享' : '使用獨立資料庫，測完即關閉'"
              :disabled="disabled || !!state.public"
              @click="ask('test')"
              class="link"
            >
              <svg><use href="#people" /></svg>三人自測</button
            ><button id="stop" :disabled="disabled" @click="ask('stop')" class="link danger">
              <svg><use href="#power" /></svg>備份並關房
            </button>
          </div>
          <p class="fine" id="tested" v-if="state.tested === 'ok' || state.tested === 'failed'">
            {{ state.tested === 'ok' ? '本機三人自測通過' : '自測中斷，請查看執行紀錄。' }}
          </p>
        </div>
      </section>
      <section class="card">
        <div class="kicker">02 <i></i> 邀請</div>
        <h2>邀請朋友</h2>
        <div id="privatePanel" v-if="!state?.public && sharingEnabled">
          <label for="emails">朋友的電子郵件地址</label>
          <textarea
            rows="2"
            id="emails"
            v-model="emails"
            :disabled="disabled"
            spellcheck="false"
            autocomplete="off"
            maxlength="1400"
            placeholder="每人一行，或用逗號分隔"
          ></textarea>
          <p class="fine">
            朋友用名單內的信箱收取 Cloudflare 驗證碼。房主在本機玩，免填自己的信箱。
          </p>
          <button
            class="full"
            id="share"
            :disabled="disabled || !state?.up || !emails.trim()"
            @click="run('share', emails)"
          >
            <svg><use href="#mail" /></svg>開放邀請
          </button>
        </div>
        <div id="sharingPaused" v-else-if="!state?.public">
          <p class="fine">{{ state?.shareUnavailable ?? '控制台尚未確認可開放邀請。遠端遊玩請直接部署到 VPS。' }}</p>
          <p class="fine">
            <a href="https://github.com/cloudflare/cloudflared/issues/1752" target="_blank" rel="noreferrer">查看 Cloudflare 問題 #1752 ↗</a>
          </p>
          <button class="full" id="share" disabled>
            <svg><use href="#mail" /></svg>開放邀請
          </button>
        </div>
        <div id="sharing" v-else>
          <div class="line">
            <span id="allowed">{{ state.count }} 個受邀信箱</span
            ><button id="private" :disabled="disabled" @click="ask('private')" class="link danger">
              停止分享
            </button>
          </div>
          <label for="invite">貼上遊戲大廳複製的邀請連結</label>
          <input
            id="invite"
            v-model="invite"
            :disabled="disabled"
            type="url"
            autocomplete="off"
            spellcheck="false"
            placeholder="續玩原戰役可留空"
          />
          <p class="fine" id="linkHint">{{ link.hint }}</p>
          <div class="line">
            <input
              id="result"
              ref="result"
              :value="link.url"
              @click="result?.select()"
              spellcheck="false"
              readonly
              aria-label="給朋友的網址"
            /><button
              class="primary"
              id="copy"
              :disabled="disabled || !link.url"
              @click="copy(result)"
            >
              <svg><use href="#copyIcon" /></svg>複製
            </button>
          </div>
          <p class="fine">
            <a
              id="publicDecks"
              :href="state.public + '/try-decks/'"
              target="_blank"
              rel="noreferrer"
              >朋友用的試玩牌組頁 ↗</a
            >
            可複製此連結給朋友。
          </p>
          <p id="copied" class="fine" role="status">{{ copied }}</p>
        </div>
      </section>
    </div>
    <details id="storage">
      <summary>
        <svg><use href="#archive" /></svg>戰役備份<span id="last" class="meta">{{
          state?.latest.length ? '最近一次 ' + timeName(state.latest[0]) : '尚無備份'
        }}</span
        ><svg><use href="#caret" /></svg>
      </summary>
      <div class="body">
        <p>
          正常關房會自動備份帳號、牌組與戰役。還原時會另存目前進度，再切換到新的資料庫。備份含私人資料，請自行保管。
        </p>
        <div class="line wrap">
          <button id="backup" :disabled="disabled || !state?.up" @click="run('backup')">
            立即備份</button
          ><button id="files" :disabled="disabled" @click="run('files')">開啟備份資料夾</button>
        </div>
        <div class="line wrap" id="restoreLine" v-if="state?.latest.length">
          <select id="dumps" v-model="selected" :disabled="disabled" aria-label="選擇備份">
            <option v-for="name in state.latest" :key="name" :value="name">
              {{ timeName(name) }}
            </option></select
          ><button
            id="restore"
            :disabled="disabled || !state.up || !!state.public || !selected"
            @click="ask('restore')"
          >
            還原所選備份
          </button>
        </div>
        <p class="fine">
          備份與還原都需要先啟動遊戲。還原前請停止分享，關閉遊戲分頁。自備圖檔請另外保存。
        </p>
      </div>
    </details>
    <details id="journal">
      <summary>
        執行紀錄<span id="revision" class="meta" v-if="state">版本 {{ state.version }}</span
        ><svg><use href="#caret" /></svg>
      </summary>
      <div class="body">
        <div id="log">
          <template v-if="state?.log.length"
            ><div v-for="(item, index) in state.log" :key="index">
              <time>{{ item.time }}</time
              >{{ item.text }}
            </div></template
          ><template v-else>目前沒有執行紀錄。</template>
        </div>
        <p class="fine" id="project" v-if="state">
          Docker 專案 {{ state.project }} · 資料格式 {{ state.schema }} · 圖檔
          {{ state.art ? '離線模式' : '本機快取，可向 CDN 下載' }}
        </p>
      </div>
    </details>
    <footer>
      <span>ARKHAM HOST <b>✧</b> 1.2.1 · 繁中試玩版</span
      ><button
        id="exit"
        :title="state?.up ? '請先備份並關房' : '結束本機管理程式'"
        :disabled="disabled || !!state?.up"
        @click="run('exit')"
        class="link"
      >
        關閉控制台
      </button>
    </footer>
  </main>
  <HostGuide ref="guide" :sharing-enabled="sharingEnabled" />
  <dialog id="confirm" ref="confirmation" aria-labelledby="ask">
    <h2 id="ask">{{ question && prompts[question.action][0] }}</h2>
    <p id="detail">{{ question?.detail }}</p>
    <div class="line">
      <button id="cancel" autofocus @click="confirmation?.close()">取消</button>
      <button id="accept" class="primary" :disabled="disabled" @click="accept">確定</button>
    </div>
  </dialog>
</template>
