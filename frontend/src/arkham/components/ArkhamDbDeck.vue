<script lang="ts" setup>
import { onBeforeUnmount, ref, watch } from 'vue'
import { imgsrc, arkhamDBBaseUrl, processArkhamBuildDeck } from '@/arkham/helpers'
import { isUsableDecklist } from '@/arkham/upgradeDeckUpload'
import type { ArkhamDbDecklist } from '@/arkham/types/Deck'

const model = defineModel<ArkhamDbDecklist | null>()
const deck = ref('')
const error = ref<string | null>(null)
const deckSource = ref('')

const arkhamDbRegex = /^https:\/\/(?:[a-z0-9-]+\.)?arkhamdb\.com\/(deck(?:list)?)(?:\/view)?\/(\d+)(?=[/?#]|$)/i
const arkhamBuildShareRegex = /^https:\/\/arkham\.build\/(?:deck\/view|share(?:\/view)?)\/([\w-]+)(?=[/?#]|$)/i
const arkhamBuildDecklistRegex = /^https:\/\/arkham\.build\/decklist(?:\/view)?\/([\w-]+)(?=[/?#]|$)/i

let pending: AbortController | undefined

function resetLink() {
  pending?.abort()
  model.value = null
  error.value = null
}

// Editing invalidates the previous deck immediately, even before change fires on blur.
watch(deck, resetLink, { flush: 'sync' })
onBeforeUnmount(() => pending?.abort())

async function loadDeck() {
  resetLink()
  const link = deck.value.trim()
  if (!link) return

  const db = link.match(arkhamDbRegex)
  const share = link.match(arkhamBuildShareRegex)
  const list = link.match(arkhamBuildDecklistRegex)
  if (!db && !share && !list) {
    error.value = 'upgrade.unrecognizedUrl'
    return
  }

  const url = db
    ? `${arkhamDBBaseUrl}/api/public/${db[1].toLowerCase()}/${db[2]}`
    : `https://api.arkham.build/v1/public/share/${share?.[1] ?? list?.[1]}${list ? '?type=decklist' : ''}`
  deckSource.value = db ? 'ArkhamDB' : 'arkham.build'
  pending = new AbortController()
  const { signal } = pending
  try {
    const response = await fetch(url, { signal })
    if (signal.aborted) return
    if (!response.ok) {
      error.value = response.status === 404 && !db
        ? (share ? 'newDeck.shareNotFound' : 'newDeck.listNotFound')
        : 'upgrade.fetchFailed'
      return
    }
    const data = await response.json()
    if (signal.aborted) return
    const result = db ? { ...data, url } : processArkhamBuildDeck(data, url)
    if (!isUsableDecklist(result)) {
      error.value = 'upgrade.fetchUnusable'
    } else if (Object.keys(result.slots).length === 0) {
      error.value = 'newDeck.empty'
    } else {
      model.value = result
    }
  } catch {
    if (!signal.aborted) error.value = 'upgrade.fetchFailed'
  }
}

function pasteDeck(evt: ClipboardEvent) {
  if (evt.clipboardData) {
    deck.value = evt.clipboardData.getData('text').trim()
    return loadDeck()
  }
}
</script>

<template>
  <input
    type="url"
    v-model="deck"
    @change="loadDeck"
    @paste.prevent="pasteDeck($event)"
    :placeholder="$t('create.deckUrlPlaceholder')"
  />
  <div v-if="error" role="alert" class="error">
    <p>{{ $t(error, { deckSource }) }}</p>
    <img v-if="error === 'newDeck.shareNotFound'" :src="imgsrc('ui/arkham-build-public-share.jpg')" />
  </div>
</template>

<style scoped>
input {
  outline: 0;
  border: 1px solid #000;
  padding: 15px;
  background: #F2F2F2;
  width: 100%;
  margin-bottom: 10px;
}

.error {
  background-color: var(--survivor-extra-dark);
  width: 100%;
  margin-bottom: 10px;
  padding: 10px;
  border-radius: 5px;
  display: flex;
  flex-direction: column;
  gap: 10px;
  text-transform: uppercase;
  img {
    flex: 0;
    max-width: fit-content;
    border-radius: 5px;
  }
}
</style>
