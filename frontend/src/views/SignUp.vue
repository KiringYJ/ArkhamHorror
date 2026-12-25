<script lang="ts" setup>
import { ref, reactive } from 'vue'
import { authErrorKey } from '@/authErrors'
import { useUserStore } from '@/stores/user'
import { useRoute, useRouter } from 'vue-router'
import type { Registration } from '@/types'

const route = useRoute()
const router = useRouter()
const store = useUserStore()
const registration = reactive<Registration>({
  username: '',
  email: '',
  password: '',
})
const submitting = ref(false)
const signUpError = ref<string | null>(null)

async function register() {
  if (submitting.value) return
  submitting.value = true
  signUpError.value = null
  try {
    try {
      const invite = route.query.invite
      await store.register({
        ...registration,
        ...(typeof invite === 'string' && invite ? { invitationCode: invite } : {}),
      })
    } catch (error) {
      signUpError.value = authErrorKey(error, 'register')
      return
    }
    const { nextUrl } = route.query
    await router.push(typeof nextUrl === 'string' && nextUrl.startsWith('/') && !nextUrl.startsWith('//') ? nextUrl : '/')
  } finally {
    submitting.value = false
  }
}
</script>

<template>
  <form @submit.prevent="register">
    <header><i class="secret"></i></header>
    <div v-if="signUpError" class="error" role="alert">{{ $t(signUpError) }}</div>
    <section>
      <div>
        <input
          required
          v-model="registration.username"
          type="text"
          :aria-label="$t('username')"
          :placeholder="$t('username')"
        />
      </div>
      <div>
        <input
          required
          v-model="registration.email"
          type="email"
          :aria-label="$t('email')"
          :placeholder="$t('email')"
        />
      </div>
      <div>
        <input
          required
          v-model="registration.password"
          type="password"
          :aria-label="$t('password')"
          :placeholder="$t('password')"
        />
      </div>
      <div>
        <button :disabled="submitting">{{$t('register')}}</button>
      </div>
    </section>
  </form>
</template>

<style scoped>
form {
  margin: 0 auto;
  margin-top: 10vh;
  width: 50vw;
  max-width: 400px;
}

section {
  border-radius: 3px;
  padding: 10px;
}

header {
  text-align: center;
}

.error {
  background: #e3cccd;
  color: #900000;
  border-radius: 5px;
  margin: 10px 5px;
  padding: 5px 10px;
}

input {
  outline: 0;
  border: 0;
  padding: 15px;
  background: var(--background-dark);
  width: 100%;
  margin-bottom: 10px;
}

button {
  outline: 0;
  padding: 15px;
  background: var(--button-1);
  text-transform: uppercase;
  color: white;
  border: 0;
  width: 100%;
  &:hover {
      background: hsl(80, 35%, 32%);
  }
}

i.secret {
  font-family: 'Arkham';
  font-style: normal;
  font-weight: normal;
  font-variant: normal;
  text-transform: none;
  line-height: 1;
  font-size: 5em;
  color: #15192C;
  -webkit-font-smoothing: antialiased;
  position: relative;

  &:before {
    font-family: "Arkham";
    content: "\0048";
  }
}
</style>
