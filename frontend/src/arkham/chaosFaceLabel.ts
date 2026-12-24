import { useI18n } from 'vue-i18n'
import { chaosTokenKey } from '@/arkham/types/ChaosToken'

export function useChaosFaceLabel() {
  const { t } = useI18n()
  return (face: string) => t(`log.token.${chaosTokenKey(face)}`, face)
}
