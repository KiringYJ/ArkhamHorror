<script setup lang="ts">
import { useRoute } from 'vue-router';
import { computed, h } from 'vue';
import { useI18n } from 'vue-i18n';
import { projectRepository } from '@/projectLinks'

const route = useRoute();
const { t, tm } = useI18n();
const isSupportPage = computed(() => route.query.support !== undefined);

// Native clients resolve these linked messages as text. The web page
// supplies the destinations, so translations cannot inject HTML or URLs.
const links = new Map([
  ['game', 'https://www.fantasyflightgames.com/en/products/arkham-horror-the-card-game/'],
  ['author', 'https://github.com/halogenandtoast'],
  ['repository', projectRepository],
])

const AboutBody = ({ message }: { message: string }) => {
  const body: unknown = tm(message)
  if (typeof body !== 'string') return t(message)
  return body.split(/@:\{'about\.links\.(\w+)'\}/g).map((part, index) => {
    if (index % 2 === 0) return part
    const label = t(`about.links.${part}`)
    const href = links.get(part)
    return href ? h('a', { href }, label) : label
  })
}
</script>
<template>
  <div class="page-container">
    <div class="page-content column">
      <section class="column" :class="{ focus: isSupportPage }">
        <h2 class="title">{{ t('about.supportTitle') }}</h2>
        <div class="box column">
          <p>{{ t('about.supportBody') }}</p>

          <p><a href="https://patreon.com/HalogenAndToast?utm_medium=unknown&utm_source=join_link&utm_campaign=creatorshare_creator&utm_content=copyLink">Patreon</a></p>

          <p>{{ t('about.supportNote') }}</p>
        </div>
      </section>
      <section class="column">
        <h2 class="title">{{ t('about.copyrightTitle') }}</h2>
        <div class="box column">
          <p><AboutBody message="about.copyrightBody" /></p>

          <p>{{ t('about.copyrightArtwork') }}</p>
        </div>
      </section>
      <section class="column">
        <h2 class="title">{{ t('about.projectTitle') }}</h2>

        <div class="box"><AboutBody message="about.projectBody" /></div>
      </section>
    </div>
  </div>
</template>

<style scoped>
.focus {
  .box {
    border: 1px solid var(--select);
    a {
      color: var(--select);
    }
  }
}

@media (max-width: 768px) {
  .page-content {
    width: 100%;
    padding: 20px 12px 10px;
    box-sizing: border-box;
  }
}
</style>
