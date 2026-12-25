import { isAxiosError } from 'axios'

export class SessionError extends Error {
  constructor(readonly key: 'authUnexpectedResponse' | 'accountCreatedSignIn' | 'authProfileFailed') {
    super(key)
  }
}

export function authErrorKey(error: unknown, action: 'register' | 'authenticate') {
  if (error instanceof SessionError) return error.key
  if (!isAxiosError(error)) return 'authUnexpectedResponse'
  if (!error.response) return 'authConnectionFailed'
  const { status, data } = error.response
  if (status === 400) return 'authInvalidInput'
  if (status === 401 && action === 'authenticate') {
    // A proxy may return its own HTML sign-in page before the game sees the request.
    if (typeof data === 'string' && data.trimStart().startsWith('<')) return 'authUnexpectedResponse'
    return 'invalidEmailOrPassword'
  }
  if (status === 403) {
    if (action === 'register' && data?.code === 'registrationInvitationRequired') {
      return 'registrationInvitationRequired'
    }
    return 'authAccessDenied'
  }
  if (status === 409 && action === 'register' && data?.code === 'registrationConflict') {
    return 'usernameOrEmailAlreadyTaken'
  }
  if (status === 429) return 'authRateLimited'
  if (status >= 500) return 'serviceUnavailable'
  return 'authUnexpectedResponse'
}
