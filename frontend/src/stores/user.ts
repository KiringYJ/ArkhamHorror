import { defineStore } from 'pinia'
import { ref } from 'vue'
import api from '@/api';
import { SessionError } from '@/authErrors'
import { verificationRequired } from '@/tunnelAccess'
import { getToken, setToken, clearToken } from '@/authToken';
import {
  Credentials,
  Registration,
  Authentication,
  User,
} from '@/types';

export interface UserState {
  currentUser: User | null
  token: string | null
}

export const useUserStore = defineStore("user", () => {
  const currentUser = ref<User | null>(null)
  const token = ref<string | null>(null)
  const isAdmin = ref(false)
  let sessionVersion = 0
  // set when the server rejected our token rather than the player signing out,
  // so the sign-in form can say why they are looking at it
  const sessionExpired = ref(false)

  async function startSession(action: 'register' | 'authenticate', fields: Credentials | Registration) {
    const version = ++sessionVersion
    const { data } = await api.post<Authentication>(action, fields)
    if (typeof data?.token !== 'string' || !data.token.trim()) {
      throw new SessionError('authUnexpectedResponse')
    }
    try {
      await loadProfile(data.token, version)
      sessionExpired.value = false
    } catch {
      throw new SessionError(action === 'register' ? 'accountCreatedSignIn' : 'authProfileFailed')
    }
  }

  function authenticate(credentials: Credentials) {
    return startSession('authenticate', credentials)
  }

  function register(registration: Registration) {
    return startSession('register', registration)
  }

  function logout() {
    clearToken()
    delete api.defaults.headers.common.Authorization
    signOut()
  }

  async function loadProfile(candidate: string, version: number) {
    // Keep an unverified token out of storage and unrelated requests.
    const authorization = `Token ${candidate}`
    const { data } = await api.get<User>('whoami', { headers: { Authorization: authorization } })
    // A late response must not undo a logout or replace a newer session.
    if (version !== sessionVersion || typeof data?.username !== 'string' || typeof data.email !== 'string'
      || typeof data.admin !== 'boolean' || typeof data.beta !== 'boolean') {
      throw new SessionError('authUnexpectedResponse')
    }
    setToken(candidate)
    api.defaults.headers.common.Authorization = authorization
    token.value = candidate
    currentUser.value = data
    isAdmin.value = data.admin
  }

  async function setCurrentUser() {
    if (!token.value) return
    const version = sessionVersion
    try {
      await loadProfile(token.value, version)
    } catch {
      if (version === sessionVersion && !verificationRequired.value) logout()
    }
  }

  async function deleteAccount() {
    await api.delete('account')
    logout()
  }

  async function loadUserFromStorage() {
    if (currentUser.value) return
    const tokenFromStorage = getToken();
    if (tokenFromStorage !== null) {
      token.value = tokenFromStorage
      await setCurrentUser()
    }
  }

  function signOut() {
    sessionVersion++
    currentUser.value = null
    token.value = null
    isAdmin.value = false
  }

  return { token, currentUser, isAdmin, sessionExpired, loadUserFromStorage, authenticate, register, logout, deleteAccount, setCurrentUser }
})
