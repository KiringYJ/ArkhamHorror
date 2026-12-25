<script setup lang="ts">
import { useRoute } from 'vue-router'

const route = useRoute()
</script>

<template>
  <footer v-if="!route.params.gameId" class="copyright">
    <div>{{ $t('about.copyrightBody') }}</div>
    <div>{{ $t('about.copyrightArtwork') }}</div>
  </footer>
</template>

<style scoped>
.copyright {
  flex: none;
  padding: 4px 12px;
  font-size: 0.75rem;
  line-height: 1.4;
  text-align: center;
  color: color-mix(in srgb, var(--text) 75%, var(--background));
  max-height: 20vh;
  overflow-y: auto;
}
</style>
