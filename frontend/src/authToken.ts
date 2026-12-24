// The sign-in cookie can be shared across subdomains when a parent domain
// is configured. Tokens saved before the cookie existed load from localStorage.
const KEY = 'arkham-token'
const MAX_AGE = 60 * 60 * 24 * 365

// Leave the domain unset for a host-only cookie. Cookies are shared across
// ports on the same host.
const cookieDomain = import.meta.env.VITE_SHARED_LOGIN_DOMAIN || ''

function cookieAttributes(maxAge: number, scope = cookieDomain): string {
  const domain = scope ? `; Domain=${scope}` : ''
  const secure = window.location.protocol === 'https:' ? '; Secure' : ''
  return `; Path=/; Max-Age=${maxAge}; SameSite=Lax${domain}${secure}`
}

function cookieValue() {
  return document.cookie.split('; ').find((c) => c.startsWith(`${KEY}=`))?.slice(KEY.length + 1)
}

function readLocalStorage(): string | null {
  try {
    return localStorage.getItem(KEY)
  } catch {
    return null
  }
}

export function getToken(): string | null {
  const fromCookie = cookieValue()
  if (fromCookie) return decodeURIComponent(fromCookie)
  const stored = readLocalStorage()
  if (stored) setToken(stored)
  return stored
}

export function setToken(token: string) {
  document.cookie = `${KEY}=${encodeURIComponent(token)}${cookieAttributes(MAX_AGE)}`
  try {
    localStorage.setItem(KEY, token)
  } catch {
    // storage can be unavailable (private mode); the cookie still holds it
  }
}

export function clearToken() {
  const expire = (scope: string) => {
    document.cookie = `${KEY}=${cookieAttributes(0, scope)}`
  }
  expire('')
  if (cookieDomain) expire(cookieDomain)

  // A previous build may have shared this login at a different domain.
  // document.cookie omits the scope, so try expiry only while a token remains.
  const labels = window.location.hostname.split('.')
  while (labels.length > 1 && cookieValue()) {
    expire(labels.join('.'))
    labels.shift()
  }
  try {
    localStorage.removeItem(KEY)
  } catch {
    // nothing stored
  }
}
