import './styles/index.css'
import { createApp } from 'vue'
import { createPinia } from 'pinia'
import FloatingVue from 'floating-vue'
import { createVfm } from 'vue-final-modal'
import App from './App.vue'
import router from './router'
import api from '@/api'
import { useUserStore } from '@/stores/user'
import { FontAwesomeIcon } from "@fortawesome/vue-fontawesome";
import { library } from "@fortawesome/fontawesome-svg-core";
import { faExpeditedssl } from "@fortawesome/free-brands-svg-icons";
import { faCode, faFilter, faGear, faLayerGroup, faBan, faCircleExclamation, faGhost, faLocationDot, faSearch, faList, faImage, faAngleDown, faUndo, faTrash, faEye, faCopy, faExternalLink, faRefresh, faBook, faChevronLeft, faChevronRight, faBars, faTimes, faShieldHeart, faWrench, faPaperclip, faArrowLeft, faArrowUp, faStore, faTriangleExclamation, faShuffle, faTrophy, faDownload, faUpload, faCheckDouble, faFlask, faBug, faPen, faThumbsUp, faHourglassHalf, faCircleXmark, faCircleCheck, faClipboardCheck, faChartSimple, faRectangleList, faCircleQuestion, faBullhorn, faBoxArchive, faUserGear, faPlus, faLink, faLinkSlash, faUsers, faLock, faUnlock } from '@fortawesome/free-solid-svg-icons'
import * as VueI18n from 'vue-i18n'
import { normalizeLocale } from '@/locales/messages'
import { getToken } from '@/authToken'
import { startupMessages } from '@/startupMessages'
import { setI18n } from '@/locales/i18n'
import { preferredLanguage } from '@/locales/language'
import mitt from 'mitt';
import { installChunkRecovery, reloadIfStaleChunk } from '@/chunkRecovery'
import { hideAppLoading } from '@/appLoading'
import { verificationRequired } from '@/tunnelAccess'

library.add(faCode, faFilter, faBan, faLocationDot, faCircleExclamation, faGhost, faSearch, faList, faImage, faAngleDown, faExpeditedssl, faUndo, faTrash, faEye, faCopy, faExternalLink, faRefresh, faBook, faChevronLeft, faChevronRight, faBars, faTimes, faShieldHeart, faWrench, faPaperclip, faArrowLeft, faArrowUp, faStore, faTriangleExclamation, faShuffle, faTrophy, faGear, faLayerGroup, faDownload, faUpload, faCheckDouble, faFlask, faBug, faPen, faThumbsUp, faHourglassHalf, faCircleXmark, faCircleCheck, faClipboardCheck, faChartSimple, faRectangleList, faCircleQuestion, faBullhorn, faBoxArchive, faUserGear, faPlus, faLink, faLinkSlash, faUsers, faLock, faUnlock)

installChunkRecovery()

async function bootstrap() {
  const language = localStorage.getItem('language')
  const naviLanguage = preferredLanguage(navigator.language || 'en')
  const currentLanguage = language ?? (import.meta.env.VITE_DEFAULT_LANGUAGE === 'zh-tw' ? 'zh-tw' : naviLanguage)
  const currentLocale = normalizeLocale(currentLanguage)
  if (!language) { localStorage.setItem('language', currentLanguage) }

  const guest = getToken() === null
  const loadedMessages = await startupMessages(currentLocale, guest)

  const i18n = VueI18n.createI18n({
    locale: currentLocale, // set locale
    // A previously loaded zh bundle contains Simplified text. Do not let
    // implicit subtag fallback change zh-tw's UI after a language switch.
    fallbackLocale: { 'zh-tw': ['en'], default: ['en'] },
    legacy: false,
    warnHtmlMessage: false,
    messages: loadedMessages
  })

  setI18n(i18n)

  if (guest) {
    // The auth guard redirects private links to sign-in first. Wait for all
    // messages before entering a non-guest view, including a public deep link.
    const removeGuard = router.beforeResolve(async to => {
      if (to.meta.guest) return
      const complete = await startupMessages(currentLocale, false)
      for (const [locale, messages] of Object.entries(complete)) {
        i18n.global.setLocaleMessage(locale, messages)
      }
      removeGuard()
    })
  }

  const pinia = createPinia()
  const vfm = createVfm()
  const emitter = mitt()

  const app = createApp(App).
    use(router).
    use(pinia).
    use(FloatingVue, {
      themes: {
        'stack-indicator-popover': {
          $extend: 'dropdown',
        },
        'chaos-bag-stats-popover': {
          $extend: 'dropdown',
        },
        /* Used in four places and never registered. The others survive only by
         * passing every option explicitly; anything that leaned on the theme for
         * a default -- its triggers, say -- read undefined and threw. */
        'cards-under-popover': {
          $extend: 'dropdown',
        },
      },
    }).
    use(vfm).
    use(i18n).
    component("font-awesome-icon", FontAwesomeIcon)

  app.config.globalProperties.emitter = emitter

  /* A token the server no longer accepts (an expired session, or a rotated
   * signing secret) fails every call the same way, so it is handled once here
   * rather than in each caller: drop the dead token and send the player to sign
   * in, carrying the route they were on so signing in puts them back in their
   * game. */
  api.interceptors.response.use(undefined, (error) => {
    const path = window.location.hash.replace(/^#/, '') || '/'
    const onAuthPage = path.startsWith('/sign-in') || path.startsWith('/sign-up')
    if (error.response?.status === 401 && !onAuthPage && !verificationRequired.value) {
      const store = useUserStore()
      store.logout()
      store.sessionExpired = true
      void router.push({ path: '/sign-in', query: { nextUrl: path } })
    }
    return Promise.reject(error)
  })

  app.mount('#app')
}

/* bootstrap() dynamically imports its locale messages, so a deploy can break it
 * before the app ever mounts -- where there is no router and no error handler to
 * notice. */
void bootstrap().catch((error) => {
  /* A reload is about to replace the page, so the splash should stay up over
   * it; anything else means there is no app coming, and sitting under a
   * throbbing token forever is worse than an empty page. */
  if (!reloadIfStaleChunk(error)) {
    hideAppLoading()
    throw error
  }
})
