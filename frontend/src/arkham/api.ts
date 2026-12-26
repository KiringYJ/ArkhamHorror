import api from '@/api';
import { logRowDecoder, type LogRow } from '@/arkham/types/GameLog';
import { Game, GameDetails, GameDetailsEntry, gameDecoder, gameDetailsEntryDecoder } from '@/arkham/types/Game';
import { ArkhamDbDecklist, Deck, deckDecoder } from '@/arkham/types/Deck';
import { CardDef, cardDefDecoder } from '@/arkham/types/CardDef';
import { Difficulty } from '@/arkham/types/Difficulty';
import { Source } from '@/arkham/types/Source';
import { Token } from '@/arkham/types/Token';
import { DestinyDrawing } from '@/arkham/types/Question';
import { StandaloneSetting } from '@/arkham/types/StandaloneSetting';
import { CampaignLogSettings, Key, CampaignOption } from '@/arkham/types/CampaignSettings'
import { Achievement, achievementDecoder } from '@/arkham/types/Achievement'
import {
  CreateEventPost,
  EventDetails,
  EventListEntry,
  eventDetailsDecoder,
  eventListEntryDecoder,
} from '@/arkham/types/EpicEvent'
import * as NewGame from '@/arkham/types/NewGame'
import * as JsonDecoder from 'ts.data.json';
import { registerArtVariants } from '@/arkham/artVariants'

interface FetchData {
  playerId: string
  multiplayerMode: string
  // The Epic Multiplayer event this game is a group of, resolved server-side
  // regardless of how the player arrived (null for ordinary, non-event games).
  eventId: string | null
  game: Game
}

interface FetchReplay {
  totalSteps: number
  game: Game
}

export const fetchJoinGame = async (gameId: string): Promise<Game> => {
  const { data } = await api.get(`arkham/games/${gameId}/join`)
  return gameDecoder.decodePromise(data);
}

export const fetchGame = async (gameId: string, spectate = false): Promise<FetchData> => {
  const { data } = await api.get(`arkham/games/${gameId}${spectate ? '/spectate' : ''}`, {
    // Game GETs are also used to recover from missed websocket transitions.
    // A cache hit here can leave setup on an already-answered question.
    params: { _: Date.now() },
  })
  const { playerId, game, multiplayerMode, eventId } = data
  const gameData = await gameDecoder.decodePromise(game)
  return { playerId, game: gameData, multiplayerMode, eventId: eventId ?? null }
}

/* The "did anything happen?" probe: a single Int column, no game JSON, no lock.
 * fetchGame is the most expensive endpoint we have, so a poller asks this first
 * and only pays for the whole game when the step actually moved. */
export const fetchGameStep = async (gameId: string): Promise<number> => {
  const { data } = await api.get(`arkham/games/${gameId}/step`, { params: { _: Date.now() } })
  return data.step
}

export const fetchGameReplay = async (gameId: string, step: number): Promise<FetchReplay> => {
  const { data } = await api.get(`arkham/games/${gameId}/replay/${step}`)
  const { totalSteps, game } = data
  const gameData = await gameDecoder.decodePromise(game)
  return { game: gameData, totalSteps }
}

export interface AppNotification {
  id: number;
  body: string;
  createdAt: string;
}

export const fetchNotifications = async (): Promise<AppNotification[]> => {
  const { data } = await api.get('notifications')
  return data
}

/* --------------------------------------------------- admin: notifications ---

   The home-page banner everybody sees. There is no draft state on the server --
   the public read has no filter -- so creating one publishes it, and taking one
   down is a delete. Editing reaches whoever is still seeing it, but not anybody
   who already dismissed it: dismissal is per-browser and keyed by row id. */

export const fetchAdminNotifications = async (): Promise<AppNotification[]> => {
  const { data } = await api.get('admin/notifications')
  return data
}

/* `createdAt` is what the list is ordered by, so it is settable: without it there
 * is no way to put a new notification above one that is already up. */
export const createNotification = async (
  body: string,
  createdAt?: string,
): Promise<AppNotification> => {
  const { data } = await api.post('admin/notifications', { body, createdAt })
  return data
}

// Only what is sent is written, so re-dating one does not resend its body.
export const updateNotification = async (
  id: number,
  changes: { body?: string; createdAt?: string },
): Promise<AppNotification> => {
  const { data } = await api.put(`admin/notifications/${id}`, changes)
  return data
}

export const deleteNotification = async (id: number): Promise<void> => {
  await api.delete(`admin/notifications/${id}`)
}

/* ----------------------------------------------------------- admin: users ---

   Feature grants, for rolling one out a few accounts at a time. With no query
   the server answers with every account that has a grant on it, which is the
   list of who is already in; with one it matches username and email alike,
   which is how somebody new is found. */

export interface AdminUser {
  id: number
  username: string
  email: string
  admin: boolean
  features: string[]
}

export interface AdminUsers {
  allFeatures: string[]
  users: AdminUser[]
}

export const fetchAdminUsers = async (query?: string): Promise<AdminUsers> => {
  const { data } = await api.get('admin/users', { params: query ? { q: query } : {} })
  return data
}

/* The whole list, not a toggle: what is sent is what the account ends up with,
 * so a stale page cannot flip something it was not showing. */
export const updateUserFeatures = async (id: number, features: string[]): Promise<AdminUser> => {
  const { data } = await api.put(`admin/users/${id}/features`, { features })
  return data
}

/* What an account has been playing. Active or not is decided by the server from
 * the game's own state, not from whether a room is open for it: a room is who
 * is connected this second, and an abandoned game is still in progress.
 *
 * `total` is every game on the account, so a list capped at the server's limit
 * can say it is capped rather than reading as the whole of it. */
export interface AdminUserGame {
  active: boolean
  createdAt: string
  updatedAt: string
  game: GameDetailsEntry
}

export interface AdminUserGames {
  total: number
  games: AdminUserGame[]
}

const adminUserGameDecoder = JsonDecoder.object<AdminUserGame>(
  {
    active: JsonDecoder.boolean(),
    createdAt: JsonDecoder.string(),
    updatedAt: JsonDecoder.string(),
    game: gameDetailsEntryDecoder,
  },
  'AdminUserGame',
)

export const fetchAdminUserGames = async (id: number): Promise<AdminUserGames> => {
  const { data } = await api.get(`admin/users/${id}/games`)
  return JsonDecoder.object<AdminUserGames>(
    {
      total: JsonDecoder.number(),
      games: JsonDecoder.array(adminUserGameDecoder, 'AdminUserGame[]'),
    },
    'AdminUserGames',
  ).decodePromise(data)
}

export const findGame = async (playerId: string): Promise<GameDetailsEntry> => {
  const { data } = await api.get(`admin/games/find/${playerId}`)
  return gameDetailsEntryDecoder.decodePromise(data)
}

export const fetchGames = async (): Promise<GameDetailsEntry[]> => {
  const { data } = await api.get('arkham/games')
  return JsonDecoder.array(gameDetailsEntryDecoder, 'GameEntryDetails[]').decodePromise(data)
}

/* Games whose players have said they are happy to be watched. Already filtered
 * server-side to games in play that you have no seat in, so the home page shows
 * what comes back as-is. */
export const fetchSpectatableGames = async (): Promise<GameDetails[]> => {
  const { data } = await api.get('arkham/games/spectatable')
  const entries = await JsonDecoder.array(gameDetailsEntryDecoder, 'GameEntryDetails[]').decodePromise(data)
  return entries.filter((entry) => entry.tag === 'game') as GameDetails[]
}

/* A game on the watch list, and how many seconds since anybody at that table
 * did anything. Seconds since, rather than the timestamp, so nothing here
 * depends on the watcher's clock agreeing with the server's. */
export type SpectatableGameActivity = {
  id: string;
  idleSeconds: number;
}

const spectatableGameActivityDecoder = JsonDecoder.object<SpectatableGameActivity>(
  {
    id: JsonDecoder.string(),
    idleSeconds: JsonDecoder.number(),
  },
  'SpectatableGameActivity',
)

/* The "has the list changed?" probe, for the same reason fetchGameStep exists:
 * the list above decodes a whole game per row, so the watch page asks for the
 * ids first and pays for the list only when the set of them moves. The idle
 * times ride along, because that is the one thing about a game on the list the
 * watcher cannot get from the rows it already has. */
export const fetchSpectatableGameActivity = async (): Promise<SpectatableGameActivity[]> => {
  const { data } = await api.get('arkham/games/spectatable/digest', { params: { _: Date.now() } })
  return JsonDecoder.array(spectatableGameActivityDecoder, 'SpectatableGameActivity[]').decodePromise(data)
}


export const fetchDecks = async (): Promise<Deck[]> => {
  const { data } = await api.get('arkham/decks')
  return JsonDecoder.array(deckDecoder, 'ArkhamDeck[]').decodePromise(data);
}

export const fetchDeck = async (deckId: string): Promise<Deck> => {
 const { data } = await api.get(`arkham/decks/${deckId}`)
 return deckDecoder.decodePromise(data)
}

export type CardPoolMode = 'player' | 'campaign' | 'both'

/* `allSides` keeps the back of a double-sided card, which the listing otherwise
 * drops in favour of its front. Only the debug card picker wants them: it names a
 * card by its def, and a back such as Gold Mining Revenues has no front that could
 * stand in for it. */
export const fetchCards = async (
  cardPool: CardPoolMode | boolean = 'player',
  allSides = false,
): Promise<CardDef[]> => {
  const mode: CardPoolMode = cardPool === true ? 'both' : cardPool === false ? 'player' : cardPool
  const params = [
    ...(mode === 'player' ? [] : ['includeEncounter', `cardPool=${mode}`]),
    ...(allSides ? ['allSides'] : []),
  ]
  const query = params.length === 0 ? '' : `?${params.join('&')}`
  const { data } = await api.get(`arkham/cards${query}`)
  const cards = await JsonDecoder.array(cardDefDecoder, 'ArkhamCardDef[]').decodePromise(data)
  registerArtVariants(cards)
  return cards
}

export const fetchHomebrewCards = async (): Promise<CardDef[]> => {
  const { data } = await api.get('arkham/homebrew/cards')
  const cards = await JsonDecoder.array(cardDefDecoder, 'ArkhamHomebrewCardDef[]').decodePromise(data)
  registerArtVariants(cards)
  return cards
}

/* --------------------------------------------------------------- game stats ---

   Admin only. Read off a materialized view rather than computed per request:
   every fact here lives inside a 28kB jsonb blob per game, which costs ~0.7ms
   each to extract, so the panel reads pre-extracted columns and shows how stale
   they are. `populated` is false until the view has been built for the first
   time. */

export type StatTotals = {
  games: number
  campaignGames: number
  standaloneGames: number
  finished: number
  inProgress: number
  // Never got past deck selection: games nobody actually sat down to.
  neverStarted: number
  players: number
  // Finished games whose outcome is known, and those that ended before outcomes
  // were tracked and have not been reconstructed yet.
  won: number
  // Of the wins, how many the Campaign Guide prints as "The investigators win
  // the campaign…?" rather than stating outright.
  wonUncertain: number
  lost: number
  outcomeUnknown: number
}

export type CampaignStat = {
  id: string
  games: number
  finished: number
  inProgress: number
  neverStarted: number
  // Summed over every run of the campaign, which is what makes a success rate
  // mean something for a campaign nobody has finished yet.
  scenariosPlayed: number
  scenariosWon: number
  // Runs that reached a winning ending, a losing one, and ones that finished
  // with no outcome on record.
  won: number
  lost: number
  outcomeUnknown: number
  players1: number
  players2: number
  players3: number
  players4: number
  easy: number
  standard: number
  hard: number
  expert: number
}

export type StandaloneStat = {
  id: string
  games: number
  finished: number
  won: number
  lost: number
  isSideStory: boolean
}

export type CountStat = { key: string; count: number }

export type SideStoryInCampaign = {
  campaignId: string
  scenarioId: string
  count: number
}

export type ScenarioOutcome = { id: string; played: number; won: number }

export type CampaignProgress = {
  campaignId: string
  // How many scenarios these runs have completed. The fall from one to the next
  // is where people stop.
  scenarios: number
  games: number
}

/* Which ending a campaign's runs stopped on. `resolution` is null for a scenario
 * lost or resigned out of, the one ending with no number. Only games with a known
 * outcome appear. */
export type CampaignEnding = {
  campaignId: string
  scenarioId: string
  resolution: number | null
  result: 'Won' | 'Lost'
  certainty: 'Certain' | 'Uncertain'
  /** i18n key for the clause the guide attaches to the verdict, if any. */
  note: string | null
  count: number
}

export type AchievementStat = { id: string; earned: number; inProgress: number }

export type GameStats = {
  populated: boolean
  refreshedAt: string | null
  refreshDurationMs: number | null
  totals: StatTotals
  campaigns: CampaignStat[]
  standalones: StandaloneStat[]
  playerCounts: CountStat[]
  difficulties: CountStat[]
  variants: CountStat[]
  sideStoriesInCampaigns: SideStoryInCampaign[]
  scenarioOutcomes: ScenarioOutcome[]
  campaignProgress: CampaignProgress[]
  campaignEndings: CampaignEnding[]
  achievements: AchievementStat[]
  // Users who have earned at least one achievement: the denominator that does
  // not count people who never played as having failed to earn it.
  achievementUsers: number
  monthly: CountStat[]
  // Campaign and scenario code to title, so the panel names things without
  // loading the card catalogue.
  names: Record<string, string>
}

export const fetchGameStats = async (): Promise<GameStats> => {
  const { data } = await api.get('admin/game-stats')
  return data
}

// Rebuilds the view and returns the fresh numbers in the same response.
export const refreshGameStats = async (): Promise<GameStats> => {
  const { data } = await api.post('admin/game-stats/refresh', {})
  return data
}

/* One pass of the outcomes backfill, for games that finished before the engine
 * recorded how they ended. Bounded per call, so the panel repeats it until
 * `remaining` stops falling. `undecided` is games it looked at and would not
 * guess about — a campaign abandoned between scenarios with nothing resolved. */
export type OutcomesBackfill = {
  computed: number
  undecided: number
  remaining: number
  durationMs: number
}

export const backfillGameOutcomes = async (): Promise<OutcomesBackfill> => {
  const { data } = await api.post('admin/game-stats/outcomes', {})
  return data
}

/* What the nightly archive sweep has reclaimed, for the admin panel.
 *
 * `candidates` is capped at `candidateCap`: the backlog is a predicate over the
 * whole games table, and the page only needs to know whether it is large. */
export interface ArchiveStatsRow {
  gameId: string
  gameName: string
  state: GameArchiveState
  steps: number
  bytes: number
  archivedAt: string
  gameUpdatedAt: string
  restoredAt: string | null
  error: string | null
}

export interface ArchiveStats {
  enabled: boolean
  /* Whether the nightly job runs. Separate from `enabled`: a configured bucket
   * makes archiving possible, this is what lets a job pick games itself. */
  sweepEnabled: boolean
  bucket: string | null
  afterMonths: number
  batchSize: number
  pauseSeconds: number
  archived: number
  restoring: number
  restored: number
  failed: number
  stepsOffloaded: number
  stepsEverArchived: number
  bytesStored: number
  archivedLastDay: number
  restoredLastWeek: number
  candidates: number
  candidateCap: number
  lastSweepAt: string | null
  lastSweepMs: number | null
  recent: ArchiveStatsRow[]
}

/* Archive one game, chosen by hand -- the way to do it the first time, since a
 * sweep picks its own games by age.
 *
 * Synchronous on the server: the response carries what was stored, or why it
 * could not be. `force` is needed for a game played in the last day, which is a
 * guard against a mistyped id rather than against the operation. */
export const archiveGameNow = async (
  gameId: string,
  force = false,
): Promise<{ game: string; steps: number; bytes: number; key: string }> => {
  const { data } = await api.post(
    `admin/archives/${gameId}${force ? '?force=true' : ''}`,
    {},
    // A big game is minutes of export, upload and read-back.
    { timeout: 600000 },
  )
  return data
}

export const fetchArchiveStats = async (): Promise<ArchiveStats> => {
  const { data } = await api.get('admin/archives')
  return data
}

/* Start a sweep now.
 *
 * Rarely needed: the server claims a run a minute after every replica starts,
 * so a deploy kicks one off by itself. Answers as soon as it has started -- a
 * run drains the whole backlog, which is hours -- and 409s if one already ran in
 * the last hour, which `force` overrides. */
export const runArchiveSweep = async (force = false): Promise<void> => {
  await api.post(`admin/archives/run${force ? '?force=true' : ''}`, {})
}

export const fetchCard = async (cardCode: string): Promise<CardDef> => {
  const { data } = await api.get(`arkham/card/${cardCode}`)
  return cardDefDecoder.decodePromise(data)
}

export const fetchInvestigators = async (): Promise<string[]> => {
  const { data } = await api.get('arkham/investigators')
  return JsonDecoder.array(JsonDecoder.string(), 'string[]').decodePromise(data)
}

export const newDeck = async (
  deckId: string,
  deckName: string,
  deckUrl: string | null,
  deckList: ArkhamDbDecklist | null,
): Promise<Deck> => {
  const { data } = await api.post('arkham/decks', { deckId, deckName, deckUrl, deckList })
  return deckDecoder.decodePromise(data)
}

/* Validation reads nothing and writes nothing, so a request that produced no
 * response at all is safe to send again. Worth doing because a browser that
 * loses a request mid-flight will not retry a POST on its own -- Firefox on
 * HTTP/3 hangs here rather than falling back (see terraform's http3_enabled). */
export const validateDeck = async (deckList: ArkhamDbDecklist): Promise<void> => {
  try {
    await api.post('arkham/decks/validate', deckList, { timeout: 15000 })
  } catch (err) {
    if ((err as { response?: unknown }).response) throw err
    await api.post('arkham/decks/validate', deckList, { timeout: 15000 })
  }
}

export interface ArkhamBuildConnection {
  accountId: string
  username: string
  scopes: string[]
  missingScopes: string[]
  connectedAt: string
  refreshedAt: string
  expiresAt: string
}

export interface ArkhamBuildStatus {
  configured: boolean
  scopes: string[]
  connection: ArkhamBuildConnection | null
}

export const fetchArkhamBuildConnection = async (): Promise<ArkhamBuildStatus> => {
  const { data } = await api.get('arkham-build/connection')
  return data
}

export interface ArkhamBuildDeck {
  source: 'account' | 'arkhamdb'
  id: string | number
  updatedAt: string
  decklist: ArkhamDbDecklist
}

export interface ArkhamBuildDecks {
  decks: ArkhamBuildDeck[]
  providers: { account: boolean; arkhamdb: boolean }
}

/* The decks on the player's connected arkham.build account. Reading them is two
 * round trips upstream, so this is slower than the rest of the deck API. */
export const fetchArkhamBuildDecks = async (): Promise<ArkhamBuildDecks> => {
  const { data } = await api.get('arkham-build/decks', { timeout: 30000 })
  return data
}

export const fetchDeckList = async (url: string): Promise<ArkhamDbDecklist> => {
  const { data } = await api.post('arkham/decks/fetch', { url })
  return data
}

export const deleteDeck = (deckId: string): Promise<void> =>
  api.delete(`arkham/decks/${deckId}`);

export const syncDeck = async (deckId: string): Promise<Deck> => {
  const { data } = await api.post(`arkham/decks/${deckId}/sync`)
  return deckDecoder.decodePromise(data)
}

/* Point a saved deck at a different url. The list comes back refetched from
 * there, so the caller replaces the whole deck rather than just its url. */
export const setDeckUrl = async (deckId: string, url: string): Promise<Deck> => {
  const { data } = await api.put(`arkham/decks/${deckId}/url`, { url })
  return deckDecoder.decodePromise(data)
}

/* The API reports a rejected deck request as a JSONError (Api.Handler.Arkham.Decks). */
export const deckErrorMessage = (e: unknown): string | null => {
  const msg = (e as { response?: { data?: { errorMsg?: string } } })?.response?.data?.errorMsg
  return typeof msg === 'string' && msg.length > 0 ? msg : null
}

export const upgradeDeck = (gameId: string, investigatorId: string, deckUrl?: string, deckList?: ArkhamDbDecklist | null): Promise<void> =>
  api.put(`arkham/games/${gameId}/decks`, { deckUrl, investigatorId, deckList });

export const updateStandaloneSettings = (gameId: string, settings: StandaloneSetting[]): Promise<void> =>
  api.put(`arkham/games/${gameId}`, {tag: 'StandaloneSettingsAnswer', contents: settings })

export const updateCampaignSettings = (gameId: string, campaignLog: CampaignLogSettings): Promise<void> =>
  api.put(`arkham/games/${gameId}`, {
    tag: 'CampaignSettingsAnswer',
    contents: {
      counts: Object.entries(campaignLog.counts),
      sets: Object.entries(campaignLog.sets),
      options: campaignLog.options.flatMap((o: CampaignOption) => o.ckey ? [o.ckey] : []),
      keys: campaignLog.keys.map((o: Key) => o.key)
    }
  })

export const exchangeTokens = (gameId: string, source: Source, fromInvestigator: string, toInvestigator: string, token: Token, amount: number): Promise<void> =>
  api.put(`arkham/games/${gameId}`, { tag: 'ExchangeAmountsAnswer', source, fromInvestigator, toInvestigator, token, amount })

export const retireInvestigator = (gameId: string, investigatorId: string): Promise<void> =>
  api.put(`arkham/games/${gameId}`, { tag: 'RetireInvestigatorAnswer', investigatorId })

export const rejoinInvestigator = (gameId: string, investigatorId: string): Promise<void> =>
  api.put(`arkham/games/${gameId}`, { tag: 'RejoinInvestigatorAnswer', investigatorId })

export const joinCampaign = (gameId: string): Promise<void> =>
  api.put(`arkham/games/${gameId}`, { tag: 'JoinCampaignAnswer' })

export const setDestiny = (gameId: string, drawings: DestinyDrawing[]): Promise<void> =>
  api.put(`arkham/games/${gameId}`, { tag: 'PickDestinyAnswer', contents: drawings })

export const deleteGame = (gameId: string): Promise<void> =>
  api.delete(`arkham/games/${gameId}`)

export const updateGameRaw = (gameId: string, gameMessage: any): Promise<void> =>
  api.put(`arkham/games/${gameId}/raw`, { gameMessage })

export const setLocationOffset = (gameId: string, locationId: string, x: number, y: number): Promise<void> =>
  updateGameRaw(gameId, { tag: 'SetLocationOffset', contents: [locationId, x, y] })

export const resetLocationOffsets = (gameId: string): Promise<void> =>
  updateGameRaw(gameId, { tag: 'ResetLocationOffsets' })

export const setCardOption = (
  gameId: string,
  investigatorId: string,
  cardCode: string,
  key: string,
  value: boolean | string,
): Promise<void> =>
  updateGameRaw(gameId, { tag: 'SetCardOption', contents: [investigatorId, cardCode, key, value] })

export const setCardSilenced = (
  gameId: string,
  investigatorId: string,
  cardCode: string,
  silenced: boolean,
): Promise<void> =>
  updateGameRaw(gameId, { tag: 'SetCardSilenced', contents: [investigatorId, cardCode, silenced] })

export interface PlayabilityResponse {
  cardId: string
  cardCode: string
  checks: [string, string | null][]
}

export const fetchPlayability = async (gameId: string, investigatorId: string, cardId: string): Promise<PlayabilityResponse> => {
  const { data } = await api.post(`arkham/games/${gameId}/playability`, { investigatorId, cardId })
  return data
}

export const newGame = async (
  deckIds: (string | null)[],
  playerCount: number,
  campaignId: string | null,
  scenarioId: string | null,
  difficulty: Difficulty,
  campaignName: string,
  multiplayerVariant: string,
  includeTarotReadings: boolean,
  options: NewGame.CampaignOption[],
  strictAsIfAt?: boolean,
  // Ultimatums and Boons variant tags (e.g. "BoonOfHades"). Omitted = none.
  ultimatumsAndBoons?: string[],
  // Achievement tracking (only meaningful for campaigns with an achievement
  // catalog); backend defaults to true when omitted.
  achievementsEnabled = true,
  // List the game on the home page for anyone to watch. Backend defaults to
  // false when omitted.
  allowSpectators = false
): Promise<Game> => {
  const { data } = await api.post('arkham/games', {
    deckIds,
    playerCount,
    campaignId,
    scenarioId,
    difficulty,
    campaignName,
    multiplayerVariant,
    includeTarotReadings,
    options,
    strictAsIfAt,
    asIfRuling: strictAsIfAt == null ? undefined : strictAsIfAt ? 'chapter2' : 'chapter1',
    ultimatumsAndBoons,
    achievementsEnabled,
    allowSpectators
  })
  return gameDecoder.decodePromise(data)
}

export const fetchAchievements = async (): Promise<Achievement[]> => {
  const { data } = await api.get('arkham/achievements')
  return JsonDecoder.array(achievementDecoder, 'Achievement[]').decodePromise(data)
}

export const fetchGameAchievements = async (gameId: string): Promise<Achievement[]> => {
  const { data } = await api.get(`arkham/games/${gameId}/achievements`)
  return JsonDecoder.array(achievementDecoder, 'Achievement[]').decodePromise(data)
}

export type ClearAchievementsScope =
  | { scope: 'all' }
  | { scope: 'campaign', campaign: string }
  | { scope: 'achievement', achievement: string }

// Clears EARNED achievements only; in-progress rows keep accruing.
export const clearAchievements = (scope: ClearAchievementsScope): Promise<void> =>
  api.delete('arkham/achievements', { data: scope })

export const joinGame = async (gameId: string): Promise<Game> => {
  const { data } = await api.put(`arkham/games/${gameId}/join`)
  return gameDecoder.decodePromise(data)
}

// The axios instance has no default timeout, so a request that never answers
// never settles either. Undo holds a client-side lock for its round trip, and a
// promise that never settles leaves that lock -- and the Undo button -- stuck for
// the life of the page. Bound it: a rejected undo is recoverable, a hung one is
// not. Multi-step undos fold N patches, so they get more room than a single step.
const UNDO_TIMEOUT_MS = 30000
const UNDO_MULTI_TIMEOUT_MS = 60000

const undoRequest = (path: string, timeout: number): Promise<void> =>
  api.put(path, null, { timeout })

export const undoChoice = (gameId: string, debug: boolean): Promise<void> =>
  undoRequest(`arkham/games/${gameId}/undo${debug ? '?debug' : ''}`, UNDO_TIMEOUT_MS)

export const undoScenarioChoice = (gameId: string): Promise<void> =>
  undoRequest(`arkham/games/${gameId}/undo/scenario`, UNDO_MULTI_TIMEOUT_MS)

export const undoAction = (gameId: string): Promise<void> =>
  undoRequest(`arkham/games/${gameId}/undo/action`, UNDO_MULTI_TIMEOUT_MS)

export const undoTurn = (gameId: string): Promise<void> =>
  undoRequest(`arkham/games/${gameId}/undo/turn`, UNDO_MULTI_TIMEOUT_MS)

export const undoPhase = (gameId: string): Promise<void> =>
  undoRequest(`arkham/games/${gameId}/undo/phase`, UNDO_MULTI_TIMEOUT_MS)

export const undoRound = (gameId: string): Promise<void> =>
  undoRequest(`arkham/games/${gameId}/undo/round`, UNDO_MULTI_TIMEOUT_MS)

/* Undo back to the game step a log entry was written under: everything from
 * that entry onwards is reverted. The server refuses a step that is not in the
 * past, so a stale panel cannot roll a game forwards. */
export const undoToStep = (gameId: string, step: number): Promise<void> =>
  undoRequest(`arkham/games/${gameId}/undo/step/${step}`, UNDO_MULTI_TIMEOUT_MS)

/* Where a game's undo history is.
 *
 * A game nobody has touched in six months has its steps moved to object
 * storage by a nightly job (see Api.Arkham.Archive); the game plays normally,
 * but undo has nothing to step back through until they are fetched. The undo
 * endpoints refuse with 409 and one of these states attached, which is how the
 * client finds out -- nothing is checked in advance. */
export type GameArchiveState = 'archived' | 'restoring' | 'restored' | 'failed'

export interface GameArchive {
  state: GameArchiveState
  steps: number
  bytes: number
  archivedAt: string
  requestedAt: string | null
  restoredAt: string | null
  error: string | null
}

/* Ask for an archived undo history back.
 *
 * Returns as soon as the download is claimed, not when it has finished: the
 * outcome arrives on the game's websocket as GameUnarchived or
 * GameUnarchiveFailed. */
export const unarchiveGame = async (gameId: string): Promise<{ state: GameArchiveState }> => {
  const { data } = await api.put(`arkham/games/${gameId}/unarchive`)
  return data
}

/* Say something in the log. A real engine message rather than a side channel,
 * so it is persisted with a step, reaches the room like any other update, and
 * the rules that care what you typed -- Carcosa's HASTUR recorder -- can see
 * it. */
/* A page of scrollback: the entries immediately older than `beforeSeq`.
 *
 * The game payload only ever carries the newest 40, so this is how the rest of
 * a game's history is reached. */
export const fetchLogBefore = async (gameId: string, beforeSeq: number): Promise<LogRow[]> => {
  const { data } = await api.get(`arkham/games/${gameId}/log/before/${beforeSeq}`)
  return JsonDecoder.array(logRowDecoder, 'LogRow[]').decodePromise(data)
}

/* The scenarios a game's log covers, as step ranges, for the export dialog's
 * scope picker. Empty for a game whose log predates the structured overhaul:
 * there is no scenario banner row to find, so only the whole log can be
 * exported. */
export type LogExportSection = {
  index: number
  /* Absent when the banner row's payload would not decode: the client names the
   * section from `cardCode`, or says it cannot. */
  name: string | null
  cardCode: string | null
  fromStep: number
  untilStep: number | null
}

const logExportSectionDecoder = JsonDecoder.object<LogExportSection>(
  {
    index: JsonDecoder.number(),
    name: JsonDecoder.nullable(JsonDecoder.string()),
    cardCode: JsonDecoder.nullable(JsonDecoder.string()),
    fromStep: JsonDecoder.number(),
    untilStep: JsonDecoder.nullable(JsonDecoder.number()),
  },
  'LogExportSection',
)

export const fetchLogSections = async (gameId: string): Promise<LogExportSection[]> => {
  const { data } = await api.get(`arkham/games/${gameId}/log/sections`)
  return JsonDecoder.array(logExportSectionDecoder, 'LogExportSection[]').decodePromise(data)
}

/* Which slice of the log to export. Both bounds absent is the whole game;
 * `scenario` only names the slice in the exported file. */
export type LogExportRange = {
  fromStep?: number
  untilStep?: number
  scenario?: string
}

export type LogExport = {
  gameName: string
  scenario: string | null
  rows: LogRow[]
}

/* The rows themselves, which the readable transcript is rendered from -- see
 * logTranscript.ts for why that happens on this side. */
export const fetchLogExport = async (gameId: string, range: LogExportRange): Promise<LogExport> => {
  const { data } = await api.get(`arkham/games/${gameId}/log/export`, { params: range })
  const rows = await JsonDecoder.array(logRowDecoder, 'LogRow[]').decodePromise(data.rows)
  return { gameName: data.gameName, scenario: data.scenario ?? null, rows }
}

/* The same endpoint as a file to save, for the formats nothing has to render:
 * the raw rows, or the server's own trace text. */
export const fetchLogExportFile = async (
  gameId: string,
  range: LogExportRange,
  format: 'json' | 'trace',
): Promise<Blob> => {
  const { data } = await api.get(`arkham/games/${gameId}/log/export`, {
    params: { ...range, format },
    responseType: 'blob',
  })
  return data
}

export const sayInLog = (gameId: string, investigatorId: string, text: string): Promise<void> =>
  /* The null is the speaker's name: the API fills it from the authenticated
   * session, so sending one here would be ignored anyway. */
  updateGameRaw(gameId, { tag: 'ChatMessage', contents: [investigatorId, null, text] })

export const importGame = async (formData: FormData, multiplayerVariant: string): Promise<Game> => {
  const { data } = await api.post(`arkham/games/import?multiplayerVariant=${multiplayerVariant}`, formData, { headers: { 'Content-Type': 'multipart/form-data' } })
  return gameDecoder.decodePromise(data)
}

export const fetchOpenSeats = async (gameId: string): Promise<string[]> => {
  const { data } = await api.get(`arkham/games/${gameId}/open-seats`)
  return data as string[]
}

export const claimSeat = async (gameId: string, investigatorId: string): Promise<void> => {
  await api.post(`arkham/games/${gameId}/claim-seat`, { investigatorId })
}

// "Epic Multiplayer" events ---------------------------------------------------

export const fetchEvents = async (): Promise<EventListEntry[]> => {
  const { data } = await api.get('arkham/events')
  return JsonDecoder.array(eventListEntryDecoder, 'EventListEntry[]').decodePromise(data)
}

export const fetchEvent = async (eventId: string): Promise<EventDetails> => {
  const { data } = await api.get(`arkham/events/${eventId}`)
  return eventDetailsDecoder.decodePromise(data)
}

export const createEvent = async (payload: CreateEventPost): Promise<EventDetails> => {
  const { data } = await api.post('arkham/events', payload)
  return eventDetailsDecoder.decodePromise(data)
}

export const adjustEventCounter = (eventId: string, key: string, amount: number): Promise<void> =>
  api.post(`arkham/events/${eventId}/counter`, { key, amount })

// Mark the caller's group ready at the start barrier. Idempotent server-side; the
// countdown begins once every group has been marked ready.
export const markEventReady = async (eventId: string): Promise<void> => {
  await api.post(`arkham/events/${eventId}/ready`)
}

// Force all still-playing groups to agenda 3b when the clock runs out. Idempotent
// server-side, so it's safe for more than one client to fire it.
export const eventTimeUp = async (eventId: string): Promise<void> => {
  await api.post(`arkham/events/${eventId}/time-up`)
}

// Organizer resolves an over-threshold shared act advance for `stage`, choosing how
// many clues each group spends. `allocation` entries are { ordinal, spend }. The
// backend clears the awaiting-organizer gate + resets the pool, then broadcasts the
// updated shared state over the event ws.
export const resolveEventAdvance = async (
  eventId: string,
  stage: number,
  allocation: { ordinal: number; spend: number }[],
): Promise<void> => {
  await api.post(`arkham/events/${eventId}/resolve-advance`, { stage, allocation })
}

export const swapMainStreetInvestigators = async (
  eventId: string,
  firstGroupOrdinal: number,
  secondGroupOrdinal: number,
): Promise<void> => {
  await api.post(`arkham/events/${eventId}/swap-main-street`, { firstGroupOrdinal, secondGroupOrdinal })
}

export const replicateAberration = async (
  eventId: string,
  groupOrdinal: number,
  cardCode: string,
  target: unknown,
): Promise<void> => {
  await api.post(`arkham/events/${eventId}/replicate`, { groupOrdinal, cardCode, target })
}

export const deleteEvent = async (eventId: string): Promise<void> => {
  await api.delete(`arkham/events/${eventId}`)
}

// Builds a websocket URL for an /api/v1 path: same origin as the page, http(s) ->
// ws(s) rewrite, and `?token=` auth appended (the GET upgrades to a websocket).
// Shared by the event socket here and the game socket in views/Game.vue.
export const buildWebsocketUrl = (path: string, token?: string | null): string => {
  const baseURL = `${window.location.protocol}//${window.location.hostname}${window.location.port ? `:${window.location.port}` : ''}`
  return `${baseURL}${path}?token=${token}`
    .replace(/https/, 'wss')
    .replace(/http/, 'ws')
}

export const eventWebsocketUrl = (eventId: string, token: string | null): string =>
  buildWebsocketUrl(`/api/v1/arkham/events/${eventId}`, token)
