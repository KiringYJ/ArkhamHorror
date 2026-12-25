import { ref } from 'vue'

// A protected Quick Tunnel can redirect public GETs to the email gate while
// returning 401 for writes. Neither response invalidates the game token.
export const verificationRequired = ref(false)

export function isQuickTunnel() {
  return window.location.hostname.endsWith('.trycloudflare.com')
}

export async function checkGameHealth() {
  try {
    const response = await fetch('/health', {
      cache: 'no-store',
      redirect: isQuickTunnel() ? 'manual' : 'follow',
      signal: AbortSignal.timeout(6000),
    })
    if (response.type === 'opaqueredirect') verificationRequired.value = true
    return response.ok
  } catch {
    return false
  }
}
