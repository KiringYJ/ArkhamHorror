<script setup lang="ts">
import { onBeforeUnmount, onMounted, ref } from 'vue'
import type { AnimationItem } from 'lottie-web'

const container = ref<HTMLDivElement>()
let animation: AnimationItem | undefined

onMounted(async () => {
  const [{ default: lottie }, { default: data }] = await Promise.all([
    import('lottie-web/build/player/lottie_light.js'),
    import('@/assets/processing.json'),
  ])
  // A short request can finish while the player is loading.
  if (!container.value) return
  animation = lottie.loadAnimation({
    container: container.value,
    renderer: 'svg',
    autoplay: true,
    loop: true,
    // Lottie mutates layer data. Each mount needs a fresh copy.
    animationData: structuredClone(data),
  })
})

onBeforeUnmount(() => animation?.destroy())
</script>

<template>
  <div ref="container" aria-hidden="true"></div>
</template>
