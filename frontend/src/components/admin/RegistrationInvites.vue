<script setup lang="ts">
import { onMounted, ref } from 'vue'
import { useI18n } from 'vue-i18n'
import { useRouter } from 'vue-router'
import { isAxiosError } from 'axios'
import api from '@/api'

type Invitation = { id: string; expiresAt: string }
type Invitations = { enabled: boolean; invitations: Invitation[] }

const endpoint = 'admin/registration-invites'
const props = defineProps<{ standalone?: boolean }>()
const { t } = useI18n()
const router = useRouter()
const enabled = ref(false)
const invitations = ref<Invitation[]>([])
const generated = ref<{ id: string; url: string }>()
const linkInput = ref<HTMLInputElement>()
const copied = ref(false)
const loading = ref(false)
const loadFailed = ref(false)
const accessDenied = ref(false)
const busy = ref(false)
const error = ref('')

function hideRevokedInvites(error: unknown) {
  if (!props.standalone || !isAxiosError(error) || error.response?.status !== 403) return false
  enabled.value = false
  accessDenied.value = true
  generated.value = undefined
  invitations.value = []
  return true
}

async function loadInvites() {
  if (loading.value) return
  loading.value = true
  try {
    const { data } = await api.get<Invitations>(endpoint)
    enabled.value = data.enabled
    invitations.value = data.invitations
    if (!data.enabled || !data.invitations.some(invitation => invitation.id === generated.value?.id)) {
      generated.value = undefined
    }
    loadFailed.value = false
    accessDenied.value = false
  } catch (error) {
    enabled.value = false
    loadFailed.value = !hideRevokedInvites(error)
  } finally {
    loading.value = false
  }
}

async function createInvite() {
  if (busy.value || loading.value || !enabled.value) return
  busy.value = true
  error.value = ''
  copied.value = false
  try {
    const { data } = await api.post<{ id: string; code: string }>(endpoint, {})
    const url = new URL('/', window.location.origin)
    url.hash = router.resolve({ name: 'SignUp', query: { invite: data.code } }).fullPath
    generated.value = { id: data.id, url: url.href }
    await loadInvites()
  } catch (failure) {
    if (!hideRevokedInvites(failure)) error.value = 'registrationInvites.createFailed'
  } finally {
    busy.value = false
  }
}

async function revokeInvite(id: string) {
  if (busy.value || loading.value || !enabled.value) return
  busy.value = true
  error.value = ''
  try {
    await api.delete(endpoint, { data: { id } })
    if (generated.value?.id === id) generated.value = undefined
    invitations.value = invitations.value.filter(invitation => invitation.id !== id)
    await loadInvites()
  } catch (failure) {
    if (!hideRevokedInvites(failure)) error.value = 'registrationInvites.revokeFailed'
  } finally {
    busy.value = false
  }
}

async function copyInvite() {
  const currentLink = generated.value
  if (!currentLink) return
  try {
    await navigator.clipboard.writeText(currentLink.url)
    if (generated.value === currentLink) copied.value = true
  } catch {
    linkInput.value?.focus()
    linkInput.value?.select()
  }
}

onMounted(loadInvites)
defineExpose({ loadInvites })
</script>

<template>
  <section v-if="standalone || enabled || loadFailed" class="registration-invites box" aria-labelledby="registration-invites-title">
    <h2 id="registration-invites-title">{{ t('registrationInvites.title') }}</h2>
    <p v-if="accessDenied" role="alert">{{ t('registrationInvites.accessDenied') }}</p>
    <div v-else-if="loadFailed">
      <p role="alert">{{ t('registrationInvites.loadFailed') }}</p>
      <button type="button" :disabled="loading" @click="loadInvites">
        {{ t('registrationInvites.retry') }}
      </button>
    </div>
    <template v-else-if="enabled">
      <p>{{ t('registrationInvites.help') }}</p>
      <button type="button" :disabled="busy || loading" @click="createInvite">
        {{ t('registrationInvites.create') }}
      </button>
      <div v-if="generated" class="generated-invite">
        <p>{{ t('registrationInvites.id') }} <code>{{ generated.id }}</code></p>
        <label for="registration-invite-link">{{ t('registrationInvites.link') }}</label>
        <input id="registration-invite-link" ref="linkInput" :value="generated.url" type="text" readonly>
        <button type="button" :disabled="busy || loading" @click="copyInvite">
          {{ t('registrationInvites.copy') }}
        </button>
        <button type="button" @click="generated = undefined">{{ t('registrationInvites.hide') }}</button>
        <p v-if="copied" role="status">{{ t('registrationInvites.copied') }}</p>
      </div>
      <ul v-if="invitations.length" class="invite-list">
        <li v-for="invitation in invitations" :key="invitation.id" :class="{ 'current-invite': generated?.id === invitation.id }">
          <code>{{ invitation.id }}</code>
          <span>{{ t('registrationInvites.expires', { date: new Date(invitation.expiresAt).toLocaleString() }) }}</span>
          <button type="button" :disabled="busy || loading" @click="revokeInvite(invitation.id)">
            {{ t('registrationInvites.revoke') }}
          </button>
        </li>
      </ul>
      <p v-else>{{ t('registrationInvites.empty') }}</p>
      <p v-if="error" role="alert">{{ t(error) }}</p>
    </template>
    <p v-else-if="loading" role="status">{{ t('registrationInvites.loading') }}</p>
    <p v-else>{{ t('registrationInvites.disabled') }}</p>
  </section>
</template>

<style scoped>
.registration-invites {
  padding: 14px;
}

.generated-invite,
.invite-list li {
  display: flex;
  flex-wrap: wrap;
  align-items: center;
  gap: 8px;
  margin: 8px 0;
}

.generated-invite input {
  flex: 1 1 15rem;
  min-width: 0;
}

.generated-invite > p {
  flex-basis: 100%;
  margin: 0;
}

.invite-list {
  padding-left: 0;
}

.registration-invites code {
  overflow-wrap: anywhere;
}

.invite-list .current-invite {
  border-inline-start: 4px solid var(--spooky-green);
  padding-inline-start: 8px;
}
</style>
