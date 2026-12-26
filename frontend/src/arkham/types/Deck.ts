import * as JsonDecoder from 'ts.data.json';
import { investigatorClass } from '@/arkham/helpers';
import { v2Optional } from '@/arkham/parser';

export type DeckMeta = string | Record<string, unknown>

export interface ArkhamDbDecklist {
  id: string
  url: string | null
  meta?: DeckMeta
  name: string
  investigator_code: string
  investigator_name: string
  slots: {
    [key: string]: number
  }
  sideSlots?: {
    [key: string]: number
  }
  taboo_id?: number | null
}

export function deckInvestigator(deck: Deck) {
  const list = deck.list
  if (list.meta) {
    try {
      const result = JSON.parse(list.meta)
      if (result && result.alternate_front) {
        return result.alternate_front
      }
    } catch { console.log("No parse") }
  }
  return list.investigator_code.replace(/^c/, '')
}

export function deckClass(deck: Deck) {
  const investigator = deckInvestigator(deck)
  if (investigator) {
    return investigatorClass(investigator)
  }

  return {}
}

export type DeckSort = 'name' | 'class' | 'recent'

const CLASS_ORDER = ["guardian", "seeker", "rogue", "mystic", "survivor", "neutral"] as const

/* Shared by the decks page and the in-game picker so the two agree.
 * `recent` puts never-played decks after every played one rather than mixing
 * them in at the bottom of an arbitrary order, and falls back to name so the
 * tail stays stable. */
export function sortDecks(decks: Deck[], sortBy: DeckSort): Deck[] {
  const byName = (a: Deck, b: Deck) => a.name.localeCompare(b.name)

  switch (sortBy) {
    case 'class':
      return [...decks].sort((a, b) => {
        const rank = (d: Deck) => {
          const cls = deckClass(d)
          const idx = CLASS_ORDER.findIndex(k => cls[k])
          return idx === -1 ? CLASS_ORDER.length - 1 : idx
        }
        return rank(a) - rank(b) || byName(a, b)
      })
    case 'recent':
      return [...decks].sort((a, b) => {
        const used = (d: Deck) => d.lastUsedAt ?? ''
        return used(b).localeCompare(used(a)) || byName(a, b)
      })
    default:
      return [...decks].sort(byName)
  }
}

export type DeckList = {
  investigator_code: string;
  slots: Record<string, number>;
  sideSlots?: Record<string, number>;
  meta?: string
  taboo_id?: number
}

export type Deck = {
  id: string;
  name: string;
  url : string | null;
  list: DeckList;
  /* When the deck was last taken into a game. Null for a deck never played. */
  lastUsedAt?: string | null;
}

export const deckListDecoder = JsonDecoder.object<DeckList>(
  {
    investigator_code: JsonDecoder.string(),
    slots: JsonDecoder.record<number>(JsonDecoder.number(), 'Dict<cardcode, number'),
    sideSlots: v2Optional(JsonDecoder.record<number>(JsonDecoder.number(), 'Dict<cardcode, number')),
    meta: v2Optional(JsonDecoder.string()),
    taboo_id: v2Optional(JsonDecoder.number()),
  },
  'DeckList',
);

export const deckDecoder = JsonDecoder.object<Deck>(
  {
    id: JsonDecoder.string(),
    name: JsonDecoder.string(),
    url: JsonDecoder.nullable(JsonDecoder.string()),
    list: deckListDecoder,
    lastUsedAt: v2Optional(JsonDecoder.nullable(JsonDecoder.string())),
  },
  'Deck',
);
