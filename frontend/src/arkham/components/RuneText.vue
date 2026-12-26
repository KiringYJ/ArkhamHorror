<script setup lang="ts">
import { splitRunes } from '@/arkham/helpers'

defineProps<{ text: string }>()
</script>

<template>
  <template v-for="(part, index) in splitRunes(text)" :key="index">
    <span v-if="part.rune" :class="'rune-' + part.rune" role="img" :aria-label="$t('log.rune', { rune: part.rune })" />
    <template v-else>{{ part.text }}</template>
  </template>
</template>
