<script setup lang="ts">
import { ref } from 'vue';
import { useQuestionLabels } from '@/arkham/useQuestionLabels';
import type { Game } from '@/arkham/types/Game';
import { useI18n } from 'vue-i18n';

const { t } = useI18n()

interface Props {
  game: Game
  options: string[]
}

const choice = ref(null)

const props = defineProps<Props>()
const { plainLabel } = useQuestionLabels(props)
const emit = defineEmits(['choose'])

const submit = function() {
  const option = choice.value
  if (option !== null) {
    emit('choose', option)
  }
}

</script>

<template>
  <form @submit.prevent="submit">
    <select v-model="choice">
      <option value="Choose One" disabled>{{ t('ChooseOne') }}</option>
      <option v-for="(option, idx) in options" :value="idx" :key="idx">{{ plainLabel(option) }}</option>
    </select>
    <button type="submit">{{ t('Choose') }}</button>
  </form>
</template>
