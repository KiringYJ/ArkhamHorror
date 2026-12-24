<script lang="ts" setup>
import { useI18n } from 'vue-i18n'
import { computed, ref, watch } from 'vue'
import { useDebug, scenarioDebugCountsFor, scenarioTokenBagsFor } from '@/arkham/debug'
import TokenBag from '@/arkham/components/debug/TokenBag.vue'
import type { Game } from '@/arkham/types/Game'
import type { Scenario } from '@/arkham/types/Scenario'
import { formatContent } from '@/arkham/helpers'
import { chaosTokenKey, chaosTokenImage, standardTokenFaces, type TokenFace } from '@/arkham/types/ChaosToken'
import { useEscape } from '@/composable/escape'

const { t, te } = useI18n()
const props = defineProps<{
  game: Game
  scenario: Scenario
}>()

const emit = defineEmits<{ close: [] }>()

useEscape(() => emit('close'))

const debug = useDebug()
const tokenBags = computed(() => scenarioTokenBagsFor(props.scenario))

const realityAcidDebugToken1 = ref<TokenFace>('Skull')
const realityAcidDebugToken2 = ref<TokenFace>('Cultist')
const realityAcidDebugTokens: readonly TokenFace[] = standardTokenFaces

const realityAcidTokenLabel = (token: TokenFace) => {
  const key = `log.token.${chaosTokenKey(token)}`
  return te(key) ? t(key) : token
}

const tokenOptionClass = (token: TokenFace, selectedToken?: TokenFace) => ({
  'reality-acid-token-option--selected': token === selectedToken,
})

const openRealityAcidDropdown = ref<1 | 2 | null>(null)
const selectRealityAcidToken = (slot: 1 | 2, token: TokenFace) => {
  if (slot === 1) realityAcidDebugToken1.value = token
  else realityAcidDebugToken2.value = token
  openRealityAcidDropdown.value = null
}

const isNegative = (token: TokenFace) => token.startsWith('Minus')
const negativeValue = (token: TokenFace) => {
  switch (token) {
    case 'MinusOne': return 1
    case 'MinusTwo': return 2
    case 'MinusThree': return 3
    case 'MinusFour': return 4
    case 'MinusFive': return 5
    case 'MinusSix': return 6
    case 'MinusSeven': return 7
    case 'MinusEight': return 8
    default: return null
  }
}
const isNegative4To8 = (token: TokenFace) => (negativeValue(token) ?? 0) >= 4
const isNegative1Or2 = (token: TokenFace) => token === 'MinusOne' || token === 'MinusTwo'
const isNegative2Or3 = (token: TokenFace) => token === 'MinusTwo' || token === 'MinusThree'
const isSkullCultist = (token: TokenFace) => token === 'Skull' || token === 'Cultist'
const isTabletElderThing = (token: TokenFace) => token === 'Tablet' || token === 'ElderThing'
const isSymbol = (token: TokenFace) => token === 'Skull' || token === 'Cultist' || token === 'Tablet' || token === 'ElderThing'
const isZeroOrPlusOne = (token: TokenFace) => token === 'Zero' || token === 'PlusOne'
const tokenMatch = (matchA: (token: TokenFace) => boolean, matchB: (token: TokenFace) => boolean) => {
  const token1 = realityAcidDebugToken1.value
  const token2 = realityAcidDebugToken2.value
  return (matchA(token1) && matchB(token2)) || (matchA(token2) && matchB(token1))
}

const outcome = (key: string) => formatContent(t(`standalone.theBlobThatAteEverything.realityAcid.outcomes.${key}`))
const realityAcidPreview = computed(() => {
  if (tokenMatch((t) => t === 'ElderSign', isSkullCultist)) return outcome('nearestEnemy')
  if (tokenMatch((t) => t === 'ElderSign', isTabletElderThing)) return outcome('treachery')
  if (tokenMatch((t) => t === 'ElderSign', isNegative)) return outcome('heal')
  if (tokenMatch((t) => t === 'ElderSign', isZeroOrPlusOne)) return outcome('greatestFlaw')
  if (tokenMatch((t) => t === 'ElderSign', (t) => t === 'AutoFail')) return outcome('elderSignToken')
  if (tokenMatch((t) => t === 'PlusOne', isSkullCultist)) return outcome('caution')
  if (tokenMatch((t) => t === 'PlusOne', isTabletElderThing)) return outcome('ignorance')
  if (tokenMatch((t) => t === 'PlusOne', isNegative)) return outcome('friendships')
  if (tokenMatch((t) => t === 'Zero', (t) => t === 'Zero')) return outcome('locationClues')
  if (tokenMatch((t) => t === 'Zero', isNegative1Or2)) return outcome('regurgitate')
  if (tokenMatch((t) => t === 'Zero', (t) => t === 'MinusThree')) return outcome('manifold')
  if (tokenMatch((t) => t === 'Zero', isNegative4To8)) return outcome('uses')
  if (tokenMatch((t) => t === 'MinusOne', (t) => t === 'Skull')) return outcome('willpower')
  if (tokenMatch((t) => t === 'MinusOne', (t) => t === 'Cultist')) return outcome('intellect')
  if (tokenMatch((t) => t === 'MinusOne', (t) => t === 'Tablet')) return outcome('combat')
  if (tokenMatch((t) => t === 'MinusOne', (t) => t === 'ElderThing')) return outcome('agility')
  if (tokenMatch((t) => t === 'MinusOne', (t) => t === 'MinusOne')) return outcome('versatility')
  if (tokenMatch((t) => t === 'MinusOne', (t) => t === 'MinusTwo')) return outcome('cellPhone')
  if (tokenMatch((t) => t === 'MinusOne', (t) => t === 'MinusThree')) return outcome('chaosBag')
  if (tokenMatch((t) => t === 'MinusOne', isNegative4To8)) return outcome('levelCards')
  if (tokenMatch((t) => t === 'MinusTwo', isSkullCultist)) return outcome('top3Deck')
  if (tokenMatch((t) => t === 'MinusTwo', isTabletElderThing)) return outcome('top3Discard')
  if (tokenMatch((t) => t === 'MinusTwo', (t) => t === 'MinusTwo')) return outcome('deckbox')
  if (tokenMatch((t) => t === 'MinusTwo', (t) => t === 'MinusThree')) return outcome('cardSleeve')
  if (tokenMatch((t) => t === 'MinusTwo', isNegative4To8)) return outcome('teamwork')
  if (tokenMatch((t) => t === 'MinusThree', isSymbol)) return outcome('talentAsset')
  if (tokenMatch((t) => t === 'MinusThree', isNegative4To8)) return outcome('senseOfTime')
  if (tokenMatch((t) => t === 'Skull', (t) => t === 'Skull')) return outcome('ally')
  if (tokenMatch((t) => t === 'Skull', (t) => t === 'Cultist')) return outcome('events')
  if (tokenMatch((t) => t === 'Skull', (t) => t === 'Tablet')) return outcome('resources')
  if (tokenMatch((t) => t === 'Skull', (t) => t === 'ElderThing')) return outcome('skills')
  if (tokenMatch((t) => t === 'Cultist', (t) => t === 'Cultist')) return outcome('exiledCards')
  if (tokenMatch((t) => t === 'Cultist', (t) => t === 'Tablet')) return outcome('identity')
  if (tokenMatch((t) => t === 'Cultist', (t) => t === 'ElderThing')) return outcome('speed')
  if (tokenMatch((t) => t === 'Tablet', (t) => t === 'Tablet')) return outcome('cannotMove')
  if (tokenMatch((t) => t === 'Tablet', (t) => t === 'ElderThing')) return outcome('potential')
  if (tokenMatch((t) => t === 'ElderThing', (t) => t === 'ElderThing')) return outcome('doom')
  if (tokenMatch((t) => t === 'AutoFail', isSkullCultist)) return outcome('spellRitual')
  if (tokenMatch((t) => t === 'AutoFail', isTabletElderThing)) return outcome('item')
  if (tokenMatch((t) => t === 'AutoFail', (t) => t === 'PlusOne')) return outcome('discardPile')
  if (tokenMatch((t) => t === 'AutoFail', (t) => t === 'Zero')) return outcome('handSlot')
  if (tokenMatch((t) => t === 'AutoFail', (t) => t === 'MinusOne')) return outcome('success')
  if (tokenMatch((t) => t === 'AutoFail', isNegative2Or3)) return outcome('countermeasure')
  if (tokenMatch((t) => t === 'AutoFail', isNegative4To8)) return outcome('easiness')
  if (tokenMatch((t) => t === 'PlusOne', (t) => t === 'Zero')) return outcome('playerReferenceCard')
  if (tokenMatch(isNegative4To8, isSkullCultist)) return outcome('miniCard')
  if (tokenMatch(isNegative4To8, isTabletElderThing)) return outcome('yourHouse')
  if (tokenMatch(isNegative4To8, isNegative4To8)) return outcome('noSoul')
  if (tokenMatch((t) => t === 'Zero', (t) => t === 'Skull')) return outcome('voice')
  if (tokenMatch((t) => t === 'Zero', (t) => t === 'Cultist')) return outcome('foodAndDrinks')
  if (tokenMatch((t) => t === 'Zero', (t) => t === 'Tablet')) return outcome('language')
  if (tokenMatch((t) => t === 'Zero', (t) => t === 'ElderThing')) return outcome('light')
  return t('debugUi.scenario.unavailable')
})

const realityAcidDebugChoice = computed(() => {
  const tokens = props.scenario.meta?.debugRealityAcidTokens
  return Array.isArray(tokens) && tokens.length === 2 ? tokens as TokenFace[] : null
})

const realityAcidDebugChoiceLabel = computed(() => realityAcidDebugChoice.value?.map(realityAcidTokenLabel).join(' + '))

const setRealityAcidDebugTokens = () => {
  debug.send(props.game.id, {
    tag: 'ScenarioSpecific',
    contents: ['blobSetDebugRealityAcidTokens', [realityAcidDebugToken1.value, realityAcidDebugToken2.value]],
  })
}

const clearRealityAcidDebugTokens = () => {
  debug.send(props.game.id, { tag: 'ScenarioSpecific', contents: ['blobClearDebugRealityAcidTokens', null] })
}

/* The Doom of Arkham Pt II: draw and resolve the top Cthulhu deck card on demand,
 * which otherwise only happens off the agenda's forced ability at the end of the
 * enemy phase. */
const isDoomOfArkhamPartII = computed(() => props.scenario.id === 'c11688a')

const drawCthulhuCard = () => {
  debug.send(props.game.id, { tag: 'ScenarioSpecific', contents: ['debugDrawCthulhuCard', null] })
}

const debugCounts = computed(() => scenarioDebugCountsFor(props.scenario))

const countValue = (key: string) => props.scenario.counts[key] ?? 0

// Local, editable copies of each count. They are re-synced to the live value
// whenever the scenario's counts change (e.g. after applying a change).
const editedCounts = ref<Record<string, number>>({})
watch(
  () => debugCounts.value.map((c) => [c.key, countValue(c.key)] as const),
  (pairs) => {
    editedCounts.value = Object.fromEntries(pairs)
  },
  { immediate: true, deep: true }
)

const normalizedCount = (key: string) => Math.max(0, Math.trunc(editedCounts.value[key] || 0))
const countChanged = (key: string) => normalizedCount(key) !== countValue(key)

const setCount = (key: string) => {
  debug.send(props.game.id, {
    tag: 'ScenarioCountSet',
    contents: [key, normalizedCount(key)],
  })
}
</script>

<template>
  <div class="scenario-debug-modal-overlay" @click.self="emit('close')">
    <div class="scenario-debug-modal" role="dialog" aria-modal="true" aria-labelledby="scenario-debug-title" @click="openRealityAcidDropdown = null">
      <header class="scenario-debug-modal-header">
        <h2 id="scenario-debug-title">{{ $t('debugUi.scenario.title') }}</h2>
        <button type="button" :aria-label="$t('debugUi.scenario.close')" @click="emit('close')">×</button>
      </header>
      <div class="scenario-debug-options">
        <section v-for="entry in tokenBags" :key="entry.key" class="scenario-debug-section">
          <span class="scenario-debug-label">{{ entry.label }}</span>
          <TokenBag :game-id="game.id" :bag-key="entry.key" :bag="entry.bag" />
        </section>
        <section v-if="scenario.id === 'c85001'" class="scenario-debug-section">
          <span class="scenario-debug-label">{{ $t('debugUi.scenario.tokens') }}</span>
          <div class="scenario-debug-row">
            <div class="reality-acid-token-dropdown" @click.stop>
              <button
                type="button"
                class="reality-acid-token-trigger"
                :class="tokenOptionClass(realityAcidDebugToken1)"
                :title="realityAcidTokenLabel(realityAcidDebugToken1)"
                @click="openRealityAcidDropdown = openRealityAcidDropdown === 1 ? null : 1"
              >
                <img class="reality-acid-token-image" :src="chaosTokenImage(realityAcidDebugToken1)" :alt="realityAcidTokenLabel(realityAcidDebugToken1)" />
              </button>
              <div v-if="openRealityAcidDropdown === 1" class="reality-acid-token-menu">
                <button
                  v-for="token in realityAcidDebugTokens"
                  :key="`acid-1-${token}`"
                  type="button"
                  class="reality-acid-token-option"
                  :class="tokenOptionClass(token, realityAcidDebugToken1)"
                  :title="realityAcidTokenLabel(token)"
                  @click="selectRealityAcidToken(1, token)"
                >
                  <img class="reality-acid-token-image" :src="chaosTokenImage(token)" :alt="realityAcidTokenLabel(token)" />
                </button>
              </div>
            </div>
            <div class="reality-acid-token-dropdown" @click.stop>
              <button
                type="button"
                class="reality-acid-token-trigger"
                :class="tokenOptionClass(realityAcidDebugToken2)"
                :title="realityAcidTokenLabel(realityAcidDebugToken2)"
                @click="openRealityAcidDropdown = openRealityAcidDropdown === 2 ? null : 2"
              >
                <img class="reality-acid-token-image" :src="chaosTokenImage(realityAcidDebugToken2)" :alt="realityAcidTokenLabel(realityAcidDebugToken2)" />
              </button>
              <div v-if="openRealityAcidDropdown === 2" class="reality-acid-token-menu">
                <button
                  v-for="token in realityAcidDebugTokens"
                  :key="`acid-2-${token}`"
                  type="button"
                  class="reality-acid-token-option"
                  :class="tokenOptionClass(token, realityAcidDebugToken2)"
                  :title="realityAcidTokenLabel(token)"
                  @click="selectRealityAcidToken(2, token)"
                >
                  <img class="reality-acid-token-image" :src="chaosTokenImage(token)" :alt="realityAcidTokenLabel(token)" />
                </button>
              </div>
            </div>
          </div>
          <div class="reality-acid-preview">
            <span class="reality-acid-preview-label">{{ $t('debugUi.scenario.devour') }}</span>
            <span v-html="realityAcidPreview" />
          </div>
          <button type="button" @click="setRealityAcidDebugTokens">{{ $t('debugUi.scenario.use') }}</button>
          <button v-if="realityAcidDebugChoice" type="button" @click="clearRealityAcidDebugTokens">
            {{ $t('debugUi.scenario.clear', { value: realityAcidDebugChoiceLabel }) }}
          </button>
        </section>

        <section v-if="isDoomOfArkhamPartII" class="scenario-debug-section">
          <span class="scenario-debug-label">{{ $t('debugUi.scenario.cthulhu') }}</span>
          <button type="button" @click="drawCthulhuCard">{{ $t('debugUi.scenario.top') }}</button>
        </section>

        <section v-if="debugCounts.length > 0" class="scenario-debug-section">
          <div v-for="count in debugCounts" :key="count.key" class="scenario-debug-count">
            <span class="scenario-debug-label">
              {{ t(`debugUi.scenario.${count.key}`, count.label) }}
              <span class="scenario-debug-current">{{ countValue(count.key) }}</span>
            </span>
            <div class="count-editor">
              <input v-model.number="editedCounts[count.key]" type="number" min="0" class="count-input" />
              <button type="button" class="count-set" :disabled="!countChanged(count.key)" @click="setCount(count.key)">{{ $t('debugUi.scenario.set') }}</button>
            </div>
          </div>
        </section>

      </div>
    </div>
  </div>
</template>

<style scoped>
.scenario-debug-modal-overlay {
  position: fixed;
  inset: 0;
  z-index: var(--z-modal-overlay, 10000);
  background: rgba(0, 0, 0, 0.5);
  display: flex;
  align-items: center;
  justify-content: center;
  padding: 16px;
}

.scenario-debug-modal {
  width: min(560px, 100%);
  max-height: 90dvh;
  display: flex;
  flex-direction: column;
  overflow: hidden;
  border: 1px solid rgba(255, 255, 255, 0.18);
  border-radius: 8px;
  background: var(--background);
  box-shadow: 0 12px 40px rgba(0, 0, 0, 0.45);
  padding: 0;
}

.scenario-debug-modal-header {
  display: flex;
  align-items: center;
  justify-content: space-between;
  gap: 12px;
  color: white;
  padding: 16px 20px;
  border-bottom: 1px solid var(--box-border);
}

.scenario-debug-modal-header h2 {
  margin: 0;
  font-family: teutonic, sans-serif;
  font-size: 1.3rem;
  font-weight: normal;
  letter-spacing: .04em;
}

.scenario-debug-modal-header button {
  border: 0;
  background: transparent;
  color: white;
  cursor: pointer;
  font-size: 1.5rem;
  line-height: 1;
}

.scenario-debug-options {
  display: flex;
  flex-direction: column;
  gap: 16px;
  padding: 20px;
  overflow-y: auto;
  min-height: 0;
  color: var(--text);
  font-size: .85rem;
  font-weight: normal;
}

.scenario-debug-options button {
  min-width: 0;
  border: 1px solid rgba(255, 255, 255, 0.25);
  border-radius: 4px;
  background: var(--background-dark);
  color: var(--text);
  font-size: 0.8rem;
  padding: 7px 10px;
  cursor: pointer;
}

.scenario-debug-options > button,
.scenario-debug-section > button {
  background: var(--button);
}

.reality-acid-token-dropdown {
  position: relative;
  min-width: 0;
}

.scenario-debug-options .reality-acid-token-trigger {
  width: 100%;
  min-height: 40px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: rgba(0, 0, 0, 0.65);
  font-size: 1rem;
}

.reality-acid-token-trigger::after {
  content: "▾";
  position: absolute;
  right: 8px;
  font-family: sans-serif;
  font-size: 0.7rem;
  opacity: 0.7;
}

.reality-acid-token-menu {
  position: absolute;
  z-index: calc(var(--z-modal-overlay, 10000) + 1);
  top: calc(100% + 4px);
  left: 0;
  width: max-content;
  min-width: 100%;
  display: grid;
  grid-template-columns: repeat(4, 40px);
  gap: 4px;
  padding: 6px;
  border: 1px solid rgba(255, 255, 255, 0.25);
  border-radius: 6px;
  background: rgba(10, 12, 16, 0.98);
  box-shadow: 0 8px 20px rgb(0 0 0 / 55%);
}

.scenario-debug-options .reality-acid-token-option {
  width: 40px;
  height: 40px;
  display: flex;
  align-items: center;
  justify-content: center;
  background: rgba(255, 255, 255, 0.08);
  padding: 3px;
  font-size: 1rem;
}

.scenario-debug-options .reality-acid-token-option:hover,
.scenario-debug-options .reality-acid-token-option--selected {
  border-color: rgba(167, 184, 58, 0.75);
  background: rgba(95, 141, 46, 0.45);
}

.reality-acid-token-image {
  width: 30px;
  height: 30px;
  object-fit: contain;
  display: block;
}

.reality-acid-token-trigger .reality-acid-token-image {
  width: 34px;
  height: 34px;
}

.scenario-debug-section {
  display: flex;
  flex-direction: column;
  gap: 12px;
  padding: 16px;
  background: var(--box-background);
  border: 1px solid var(--box-border);
  border-radius: 6px;
}

.scenario-debug-row {
  display: grid;
  grid-template-columns: 1fr 1fr;
  gap: 6px;
}

.reality-acid-preview {
  border: 1px solid rgba(167, 184, 58, 0.45);
  border-radius: 6px;
  background: rgba(95, 141, 46, 0.18);
  padding: 8px;
  text-transform: none;
  line-height: 1.25;
}

.reality-acid-preview-label {
  display: block;
  margin-bottom: 3px;
  opacity: 0.75;
  font-size: 0.68rem;
  text-transform: uppercase;
}

.scenario-debug-label {
  color: var(--title);
  font-family: teutonic, sans-serif;
  font-size: 1.05rem;
  font-weight: normal;
  letter-spacing: .04em;
  padding-bottom: 8px;
  border-bottom: 1px solid var(--box-border);
}

.scenario-debug-current {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  min-width: 22px;
  height: 22px;
  margin-left: 6px;
  padding: 0 7px;
  border-radius: 11px;
  background: rgba(167, 184, 58, 0.22);
  border: 1px solid rgba(167, 184, 58, 0.5);
  color: #d7e58a;
  font-size: 0.8rem;
  font-weight: 700;
  vertical-align: middle;
}

.scenario-debug-count {
  display: flex;
  flex-direction: column;
  gap: 6px;
}

.count-editor {
  display: flex;
  align-items: stretch;
  gap: 8px;
}

.count-input {
  flex: 1 1 auto;
  min-width: 0;
  box-sizing: border-box;
  height: 40px;
  margin: 0;
  border: 1px solid rgba(255, 255, 255, 0.25);
  border-radius: 4px;
  background: rgba(0, 0, 0, 0.65);
  color: white;
  font-size: 1rem;
  font-weight: 700;
  text-align: center;
  padding: 0 10px;
}

.count-input:focus {
  outline: none;
  border-color: rgba(167, 184, 58, 0.75);
}

.scenario-debug-options .count-set {
  flex: 0 0 auto;
  box-sizing: border-box;
  height: 40px;
  padding: 0 16px;
  background: var(--button);
}

.scenario-debug-options button:disabled {
  opacity: 0.4;
  cursor: default;
}
</style>
