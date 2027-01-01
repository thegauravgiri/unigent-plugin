// The panel's pure half: text helpers, the rows of each view and the column and height arithmetic.
// Nothing here touches the engine, so the drawing and the key hooks can share one answer.
import type { Board, Closable, Closing, Helper, LiveAgent, Lists, Proj, TaskDoc } from './types'

export const REVIEW_WINDOW_MS = 24 * 3600 * 1000

export function block(text: string, label: string): string {
  for (const line of text.split('\n')) {
    const t = line.trim()
    if (t.toLowerCase().startsWith(label.toLowerCase())) {
      return t.slice(label.length).replace(/^[:\s]+/, '').trim()
    }
  }
  return ''
}

/** A brief's or result's section: the text after `Label:` and the lines below it, up to the next one. */
export function sectionOf(text: string, label: string): string {
  const lines = text.replace(/\r/g, '').split('\n')
  const at = lines.findIndex(l => l.toLowerCase().startsWith(`${label.toLowerCase()}:`))
  if (at < 0) return ''
  const out = [lines[at]!.slice(label.length + 1)]
  for (const l of lines.slice(at + 1)) {
    if (/^(#{1,6}\s|[A-Z][A-Za-z -]{1,30}:(\s|$))/.test(l)) break
    out.push(l)
  }
  return out.join('\n').trim()
}

export type Run = { model?: string; effort?: string }

/** The model and effort of the newest reply in a transcript's lines; only what is written there. */
export function runOf(jsonl: string): Run | undefined {
  const lines = jsonl.split('\n')
  for (let i = lines.length - 1; i >= 0; i--) {
    if (!lines[i]!.includes('"assistant"')) continue
    try {
      const o = JSON.parse(lines[i]!)
      const model = o?.type === 'assistant' ? o.message?.model : undefined
      // "<synthetic>" is Claude Code's own notice, not a reply from a model
      if (typeof model !== 'string' || !model || model.startsWith('<')) continue
      return { model, effort: typeof o.effort === 'string' && o.effort ? o.effort : undefined }
    } catch {}
  }
  return undefined
}

const modelName = (r: Run) => r.model?.replace(/^claude-/, '') ?? ''
/** "sonnet-5-6/medium", with "-" for what is not known */
export const runWords = (r: Run) => `${modelName(r) || '-'}/${r.effort || '-'}`

/** Collapse spaces but keep line breaks (for Markdown). */
export function tidy(s: string): string {
  return s
    .replace(/<[^>]+>/g, ' ')
    .split('\n')
    .map(l => l.replace(/[ \t]+/g, ' ').trimEnd())
    .join('\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim()
}

/** One line, no markdown. Underscores stay: `__init__.py` is a name, not bold text. */
export function flat(s: string): string {
  return s
    .replace(/<[^>]+>/g, ' ')
    .replace(/\*\*|`/g, '')
    .replace(/^#+\s*/gm, '')
    .replace(/\s+/g, ' ')
    .trim()
}

export function clip(s: string, n: number): string {
  const c = [...s]
  if (c.length <= n) return s
  const head = c.slice(0, Math.max(1, n - 1)).join('')
  const sp = head.lastIndexOf(' ')
  return (sp > n * 0.6 ? head.slice(0, sp) : head).replace(/[\s,;:–-]+$/, '') + '…'
}

export function firstSentence(s: string): string {
  const parts = flat(s).match(/(?:[^.!?]|[.!?](?=\S))+(?:[.!?]+(?=\s|$)|$)/g) ?? []
  const good = parts.map(x => x.trim()).find(x => x.split(/\s+/).length >= 4)
  return good ?? parts[0]?.trim() ?? ''
}

export function age(ms: number): string {
  if (!ms) return ''
  const s = Math.max(0, (Date.now() - ms) / 1000)
  if (s < 60) return `${Math.floor(s)}s`
  if (s < 3600) return `${Math.floor(s / 60)}m`
  if (s < 86400) return `${Math.floor(s / 3600)}h`
  return `${Math.floor(s / 86400)}d`
}

/** A running agent's activity for the board: the tool's own words, never a raw shell line. */
export function activityWords(line: string): string {
  let s = line.replace(/^[A-Za-z_]+ · /, '')
  s = s.replace(/\/[^\s]*\//g, '').replace(/\s*[|;&]{1,2}.*$/, '').replace(/\s+-{1,2}[a-z][\w-]*/gi, '')
  return s.trim()
}

/** Paths become their file name: `.agent/tasks/x/handoff.md` → `handoff.md`. */
export function basenames(s: string): string {
  return s.replace(/(?:[\w.~-]+\/)+([\w.-]+\.[a-z]{1,5})\b/gi, '$1')
}

export function taskStart(taskId: string): number {
  const m = /^(\d{4})(\d{2})(\d{2})-(\d{2})(\d{2})/.exec(taskId)
  if (!m) return 0
  return new Date(+m[1]!, +m[2]! - 1, +m[3]!, +m[4]!, +m[5]!).getTime()
}

/** Cut to n cells after a whole word; only a first word longer than the room is broken. */
export function wordClip(s: string, n: number): string {
  const c = [...s]
  if (c.length <= n) return s
  if (n <= 1) return n === 1 ? '…' : ''
  const head = c.slice(0, n).join('')
  const sp = head.lastIndexOf(' ')
  // a space this early is the fold mark's, not the end of a word
  const cut = sp > 2 ? head.slice(0, sp) : c.slice(0, n - 1).join('')
  return cut.replace(/[\s.,;:–-]+$/, '') + '…'
}

const COMMANDS =
  'sudo|env|git|sed|cd|ls|cat|grep|rg|awk|bash|sh|zsh|npm|npx|pnpm|yarn|node|deno|bun|python3?|pip3?|php|composer|docker|kubectl|curl|wget|make|cargo|go|claude|unigent|find|rm|cp|mv|mkdir|chmod|ssh|scp|gh|az|tail|head|echo|export|jq|xargs|tsc|pytest'
/** a lower-case program name followed by what only a command line has: a flag, a quote, an operator, a path */
const COMMAND_RE = new RegExp(`^(?:\\$ |(?:\\./)?(?:${COMMANDS})(?= )(?=.*(?:\\s-|[|;&<>'"$]|\\s[\\w.~-]*[/.:]\\w)))`)

/** A note is words for the owner: a raw command line is dropped, not shown. */
export function plain(s: string): string {
  const t = flat(s)
  return COMMAND_RE.test(t) || / (?:&&|\|\|?|2>&1) /.test(t) ? '' : t
}

/** A task's readable title: its goal, else its result's summary, else its slug's words. Cut only when drawn. */
export function taskTitle(taskId: string, goal = '', summary = ''): string {
  const words = taskId.replace(/^\d{8}-\d{4}-/, '').split('-').filter(Boolean)
  if (words[0] === 'release') {
    const version = /\b\d+\.\d+\.\d+\b/.exec(`${goal} ${summary}`)?.[0]
    if (version) return `Release ${version}`
  }
  const said = plain(firstSentence(goal)) || plain(firstSentence(summary))
  // "In the panel's list, group …": the place is the project, the rest says what the task does
  const t = said.replace(/^(?:In|On|For|At) [^,]{3,60}, /, '').replace(/[.:;,]+$/, '') || words.join(' ') || 'task'
  return t.charAt(0).toUpperCase() + t.slice(1)
}

const titleOf = (a: LiveAgent) => taskTitle(a.taskId, a.goal, a.resultSummary)

/** What a session is called where its task's row is not beside it, as in the close question. */
export function labelOf(a: LiveAgent, all: LiveAgent[]): string {
  if (a.role !== 'lead') return a.role
  const short = (x: LiveAgent) => `lead of ${wordClip(titleOf(x), 32)}`
  const mine = short(a)
  if (!all.some(x => x.sessionId !== a.sessionId && x.role === 'lead' && x.project === a.project && short(x) === mine)) return mine
  const at = /^\d{8}-(\d{2})(\d{2})/.exec(a.taskId)
  return at ? `${mine} (${at[1]}:${at[2]})` : mine
}

/** Options a question offers as (A) (B) …, each with a short label taken from the text. */
export function optionsOf(q: string): { letter: string; label: string }[] {
  // a label ends with its line: what follows the last option is not part of it
  const text = q.split('\n').map(flat).filter(Boolean).join('\n')
  const out: { letter: string; label: string }[] = []
  const re = /\(([A-E])\)/g
  let m: RegExpExecArray | null
  let prevEnd = 0
  while ((m = re.exec(text))) {
    const letter = m[1] ?? ''
    if (!letter || out.some(o => o.letter === letter)) continue
    const after = text.slice(m.index + m[0].length)
    const before = text.slice(prevEnd, m.index)
    // "(A) count all rows" → label after; "count all rows (A) or …" → label before
    const afterLabel = /^\s*[:\-–]?\s*([^()?.;\n]{3,})/.exec(after)?.[1] ?? ''
    const beforeLabel = (before.split(/[?.;:\n]|\bor\b|,/).pop() ?? '').trim()
    const useBefore = /^\s*(or\b|[?.,;]|$)/.test(after) && beforeLabel.length >= 3
    let label = (useBefore ? beforeLabel : afterLabel || beforeLabel).trim()
    label = label.replace(/^(should|do|does|is|are)\s+/i, '').replace(/\s+(or|and)$/i, '')
    out.push({ letter, label: clip(label, 200) })
    prevEnd = m.index + m[0].length
  }
  return out.length >= 2 ? out : []
}

// ---- one state per project ---------------------------------------------------------

export type Kind = 'needs' | 'running' | 'review' | 'idle' | 'other'

export function isWaiting(a: LiveAgent): boolean {
  return a.state !== 'working' && a.regStatus === 'needs-input'
}

export function kindOf(p: Proj, ag: LiveAgent | undefined): Kind {
  if (ag?.state === 'working' || p.status === 'working') return 'running'
  if (p.status === 'needs-input' || p.status === 'failed' || (ag && isWaiting(ag))) return 'needs'
  if (p.status === 'dormant') return 'other'
  if (!p.summary && !ag) return 'other'
  if (p.resultStatus.startsWith('done') && p.resultAt && Date.now() - p.resultAt < REVIEW_WINDOW_MS)
    return 'review'
  return 'idle'
}

/**
 * The highlight of the selected row and the open tab. Fixed colours, not the theme's names, so what is
 * read on it is known: each has at least 4.5:1 against `bg`, also when the terminal inverts the pair for
 * the focused button.
 */
export const HIGHLIGHT = {
  bg: '#262b36',
  text: '#ffffff',
  colours: { green: '#5fd787', yellow: '#ffd75f', cyan: '#5fd7ff', red: '#ff8787', gray: '#b2b8c2', magenta: '#d7a0ff', blue: '#9cc0ff' } as Record<string, string>,
}

export const LOOK: Record<Kind | 'stopped' | 'paused' | 'failed', { mark: string; color?: string }> = {
  needs: { mark: '▲', color: 'yellow' },
  running: { mark: '●', color: 'green' },
  review: { mark: '✓', color: 'cyan' },
  idle: { mark: '·' },
  other: { mark: '·', color: 'gray' },
  stopped: { mark: '■', color: 'gray' },
  paused: { mark: '‖', color: 'gray' },
  failed: { mark: '✕', color: 'red' },
}

/** The agent tools unigent knows: each has its own mark and full name, so neither depends on colour. */
const TOOLS: Record<string, { mark: string; name: string; color: string }> = {
  claude: { mark: '◆', name: 'Claude Code', color: 'magenta' },
  agy: { mark: '↑', name: 'Antigravity', color: 'blue' },
}

/** A missing value is from before there were other tools, so Claude Code; an unknown one keeps its own name. */
export function toolOf(value?: string): { mark: string; name: string; color: string } {
  const v = (value ?? '').trim()
  return TOOLS[v && v !== '-' ? v : 'claude'] ?? { mark: '?', name: v, color: 'gray' }
}

export const toolText = (value?: string) => `${toolOf(value).mark} ${toolOf(value).name}`

/** The two tool cells of a row: the full name, and the mark alone for a column with no room for it. */
function toolCells(value?: string): Record<string, Cell> {
  const t = toolOf(value)
  return { tool: { text: `${t.mark} ${t.name}`, color: t.color }, toolMark: { text: t.mark, color: t.color } }
}

/** How many projects run on each tool, the known ones first. */
export function toolCounts(projects: Proj[]) {
  const found = new Map<string, ReturnType<typeof toolOf> & { n: number }>()
  for (const p of projects) {
    const t = toolOf(p.tool)
    found.set(t.name, { ...t, n: (found.get(t.name)?.n ?? 0) + 1 })
  }
  const known = Object.values(TOOLS).map(t => t.name)
  const rank = (name: string) => (known.indexOf(name) + 1 || known.length + 1)
  return [...found.values()].sort((a, b) => rank(a.name) - rank(b.name) || a.name.localeCompare(b.name))
}

export function lookOf(p: Proj, k: Kind) {
  if (p.status === 'failed') return LOOK.failed
  if (k === 'idle' && (p.status === 'stopped' || p.status === 'paused')) return LOOK[p.status]
  return LOOK[k]
}

/** Cut to n cells, mid-word if need be: in a column a word's first half says more than a gap. */
export function cutCell(s: string, n: number): string {
  const c = [...s]
  return c.length <= n ? s : c.slice(0, Math.max(0, n - 1)).join('').replace(/[\s.,;:–-]+$/, '') + '…'
}

/** Pad or cut to exactly n columns. */
export function fit(s: string, n: number): string {
  if (n <= 0) return ''
  s = cutCell(s, n)
  return s + ' '.repeat(Math.max(0, n - [...s].length))
}

export function fitLeft(s: string, n: number): string {
  const c = [...s]
  return c.length >= n ? s : ' '.repeat(n - c.length) + s
}

/** Markdown tables become one line: "table · N rows". */
export function dropTables(s: string): string {
  const out: string[] = []
  let rows = 0
  const flush = () => {
    if (rows) out.push(`(table · ${Math.max(0, rows - 2)} rows)`)
    rows = 0
  }
  for (const l of s.split('\n')) {
    if (/^\s*\|/.test(l)) rows++
    else {
      flush()
      out.push(l)
    }
  }
  flush()
  return out.join('\n')
}

/** Plain prose for the panel: no tables, no Markdown marks, paths shortened. */
export function prose(s: string): string {
  return basenames(flat(dropTables(s))).replace(/\s*\[(?:\s*--?[\w=-]+\s*)+\]/g, '')
}

// ---- the four views -----------------------------------------------------------------

export type TabId = 'projects' | 'ledger' | 'queue' | 'questions'

/** Every label holds its key's letter, to underline it. */
export const TABS: { k: TabId; key: string; long: string; short: string; empty: string }[] = [
  { k: 'projects', key: 'p', long: 'Projects', short: 'Proj', empty: 'No projects registered yet.' },
  { k: 'ledger', key: 'l', long: 'Ledger', short: 'Ledger', empty: 'Nothing in the ledger yet.' },
  { k: 'queue', key: 'u', long: 'Queue', short: 'Queue', empty: 'Nothing is queued.' },
  { k: 'questions', key: 'q', long: 'Questions', short: 'Qs', empty: 'No questions waiting for you.' },
]

export type Data = { board: Board; agents: LiveAgent[]; lists: Lists; docs?: Record<string, TaskDoc> }

/** The task session that speaks for a project; other open sessions never change its state. */
export function mainAgent(agents: LiveAgent[], project: string): LiveAgent | undefined {
  const list = agents.filter(a => a.project === project && a.role === 'lead')
  return list.find(a => a.state === 'working') ?? list.find(a => a.isCurrent) ?? list[0]
}

/** The projects by what they need from the owner, most pressing first inside each group. */
export function grouped(data: Data): Record<Kind, Proj[]> {
  const asks = new Set<string>()
  // a follow-up turn answers in the transcript without rewriting result.md: prefer the newer one
  const real = data.board.projects
    .filter(p => p.path)
    .map(p => {
      // With several open sessions, a waiting one speaks for the project even while another works, so its
      // question is not hidden: the project's row then carries that session and its task.
      if (!p.others?.length) return p
      const o = p.status === 'needs-input' ? undefined : p.others.find(x => x.status === 'needs-input')
      if (!o && p.status !== 'needs-input') return p
      asks.add(p.name)
      if (!o) return p
      return {
        ...p,
        status: o.status,
        session: o.session,
        taskId: o.taskId,
        level: o.level,
        task: '',
        summary: o.summary ?? '',
        question: o.question ?? '',
        nextStep: o.nextStep ?? '',
        resultStatus: o.resultStatus ?? '',
        resultAt: o.resultAt ?? 0,
        branch: o.branch ?? '',
      }
    })
    .map(p => {
      if (asks.has(p.name)) return p
      const ag = mainAgent(data.agents, p.name)
      if (!ag || !ag.resultSummary || ag.lastAt <= p.resultAt) return p
      return {
        ...p,
        summary: ag.resultSummary,
        nextStep: ag.resultNext,
        resultStatus: ag.resultStatus || p.resultStatus,
        resultAt: ag.lastAt,
        question: ag.resultStatus.startsWith('needs') ? ag.resultSummary : p.question,
      }
    })
  const groups: Record<Kind, Proj[]> = { needs: [], running: [], review: [], idle: [], other: [] }
  for (const p of real) groups[asks.has(p.name) ? 'needs' : kindOf(p, mainAgent(data.agents, p.name))].push(p)
  groups.review.sort((x, y) => y.resultAt - x.resultAt)
  const recent = (p: Proj) => p.resultAt || taskStart(p.taskId)
  groups.idle.sort((x, y) => recent(y) - recent(x))
  groups.other.sort((x, y) => recent(y) - recent(x))
  return groups
}

/** `tail` is never cut: the text before it gives way, and `brief` stands in where even it does not fit. */
export type Cell = { text: string; color?: string; tail?: string; brief?: string }
export type Item = {
  id: string
  mark: string
  color?: string
  dim?: boolean
  bold?: boolean
  cells: Record<string, Cell>
  /** on a project's row: it has agents, and whether they show */
  expandable?: boolean
  open?: boolean
  /** on a row in the tree: the id of the row it sits under */
  parent?: string
  /** on a row in the tree: 1 under its project, 2 under its task */
  depth?: 1 | 2
  /** it is the last under its parent */
  last?: boolean
  /** its parent is the last under the project, so no line runs past it */
  lastAbove?: boolean
  /** on a task's row (or an own session's with helpers): what it groups */
  task?: TaskGroup
  /** its cells are cut after whole words */
  words?: boolean
  narrowCount?: string
  /** the agent row that stands for the project: its detail is the project's */
  main?: boolean
  helper?: Helper
  project?: Proj
  agent?: LiveAgent
  row?: string[]
  kind?: Kind
}

export function questionOf(p: Proj): string {
  return p.question || (p.status === 'failed' ? `failed: ${firstSentence(p.summary || p.task)}` : p.summary)
}

/** The state column says "failed" or "done" already, so a note beside it does not repeat the word. */
const withoutState = (s: string) => s.replace(/^(failed|done|needs input):\s*/i, '')

/** The word and look of a project's row. */
export function stateOf(p: Proj, k: Kind): { word: string; mark: string; color?: string } {
  const look = lookOf(p, k)
  if (p.status === 'failed') return { word: 'failed', ...look }
  if (k === 'needs') return { word: 'waiting', ...look }
  if (k === 'running') return { word: 'running', ...look }
  if (k === 'review') return { word: 'done', ...look }
  if (p.status === 'stopped') return { word: 'stopped', ...LOOK.stopped }
  if (p.status === 'paused') return { word: 'paused', ...LOOK.paused }
  if (p.status === 'dormant') return { word: 'dormant', ...LOOK.other }
  return { word: 'idle', ...LOOK.idle }
}

export function agentState(a: LiveAgent): { word: string; mark: string; color?: string } {
  if (a.state === 'working') return { word: 'working', ...LOOK.running }
  // the registry's needs-input is about the current session only, not an older finished one
  if (isWaiting(a) && (a.isCurrent || !a.resultStatus.startsWith('done'))) return { word: 'waiting', ...LOOK.needs }
  if (a.resultStatus.startsWith('done')) return { word: 'done', ...LOOK.review }
  if (a.resultStatus.startsWith('fail')) return { word: 'failed', ...LOOK.failed }
  return { word: 'idle', ...LOOK.idle }
}

export function helperState(h: Helper): { word: string; mark: string; color?: string } {
  if (h.state === 'working') return { word: 'working', ...LOOK.running }
  if (h.state === 'done') return { word: 'done', ...LOOK.review }
  return { word: 'idle', ...LOOK.idle }
}

const MOVED = ['dispatched', 'reused', 'replied', 'followup', 'followup-ready', 'auto-resume']
const ENDED = ['finished', 'pushed', 'pr', 'merged', 'confirmed', 'approved']

export function ledgerLook(event: string, outcome: string): { mark: string; color?: string } {
  const failedRun = (event === 'finished' || event === 'after-merge') && /failed/i.test(outcome)
  if (failedRun || /failed/i.test(event) || ['refused', 'gave-up', 'pr-conflict'].includes(event)) return LOOK.failed
  if (MOVED.includes(event)) return LOOK.running
  if (ENDED.includes(event) || (event === 'after-merge' && /^ok/i.test(outcome))) return LOOK.review
  if (event === 'paused') return LOOK.paused
  if (event === 'watchdog-stop' || event === 'closed') return LOOK.stopped
  return LOOK.idle
}

function localDay(): string {
  const d = new Date()
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}

/** A ledger or queue file's rows as cells. The ledger keeps date and time in two cells, the queue in one. */
export function datedRows(text: string): string[][] {
  return text
    .split('\n')
    .filter(l => l.startsWith('|'))
    .map(l => l.split('|').slice(1, -1).map(c => c.trim()))
    .filter(c => /^\d{4}-\d{2}-\d{2}( \d{2}:\d{2})?$/.test(c[0] ?? ''))
}

/** Ids for file rows that can repeat. Counted from the oldest, so new rows on top change none. */
function rowIds(newestFirst: string[][]): string[] {
  const count = new Map<string, number>()
  const out: string[] = []
  for (let i = newestFirst.length - 1; i >= 0; i--) {
    const key = newestFirst[i]!.join('|')
    const n = (count.get(key) ?? 0) + 1
    count.set(key, n)
    out[i] = `${key}#${n}`
  }
  return out
}

/** The cells of a "when": the full `MM-DD HH:MM`, and the short one for narrow panels. */
function whenCells(day: string, time: string): Record<string, Cell> {
  return {
    when: { text: `${day.slice(5)} ${time}`.trim() },
    whenShort: { text: day === localDay() && time ? time : day.slice(5) },
  }
}

const plural = (n: number, one: string) => `${n} ${one}${n === 1 ? '' : 's'}`

/** A project's sessions, the one that speaks for it first; each is followed by its helpers. */
function sessionsOf(agents: LiveAgent[], project: string): LiveAgent[] {
  const main = mainAgent(agents, project)
  const rank = (a: LiveAgent) => (a === main ? 0 : a.role === 'lead' ? 1 : 2)
  return agents.filter(a => a.project === project).sort((a, b) => rank(a) - rank(b))
}

/** One task of a project: its lead sessions and the helpers started for it. An own session (no task)
 * with helpers groups the same way, under no task id. */
export type TaskGroup = {
  id: string
  taskId: string
  title: string
  sessions: LiveAgent[]
  helpers: { a: LiveAgent; h: Helper }[]
}

/** A project's tasks, a working one first, then the newest; the owner's own sessions come after. */
export function tasksOf(project: string, sessions: LiveAgent[]): TaskGroup[] {
  const found = new Map<string, TaskGroup>()
  const group = (key: string, taskId: string, goal: string, summary: string) => {
    let g = found.get(key)
    if (!g) {
      const title = taskId ? taskTitle(taskId, goal, summary) : 'Your own session'
      found.set(key, (g = { id: `${project}/${key}`, taskId, title, sessions: [], helpers: [] }))
    }
    return g
  }
  for (const a of sessions) {
    const own = a.role !== 'lead' || !a.taskId
    const key = own ? `own:${a.sessionId}` : `task:${a.taskId}`
    group(key, own ? '' : a.taskId, a.goal, a.resultSummary).sessions.push(a)
    for (const h of a.helpers) {
      const earlier = !own && h.taskId && h.taskId !== a.taskId ? h.taskId : ''
      const g = earlier ? group(`task:${earlier}`, earlier, h.goal ?? '', '') : found.get(key)!
      g.helpers.push({ a, h })
    }
  }
  const busy = (g: TaskGroup) => Number(working(g) > 0)
  return [...found.values()].sort(
    (x, y) => Number(!x.taskId) - Number(!y.taskId) || busy(y) - busy(x) || taskStart(y.taskId) - taskStart(x.taskId),
  )
}

const sizeOf = (g: TaskGroup) => g.sessions.length + g.helpers.length
const working = (g: TaskGroup) =>
  g.sessions.filter(a => a.state === 'working').length + g.helpers.filter(x => x.h.state === 'working').length

/** The word and look of a task's row. */
export function taskState(g: TaskGroup): { word: string; mark: string; color?: string } {
  if (working(g)) return { word: 'working', ...LOOK.running }
  const lead = g.sessions[0]
  if (lead) return agentState(lead)
  return g.helpers.every(x => x.h.state === 'done') ? { word: 'done', ...LOOK.review } : { word: 'idle', ...LOOK.idle }
}

/** A task starts open while there is something to watch or answer; the owner's choice then stands. */
function isTaskOpen(g: TaskGroup, open: string[]): boolean {
  if (open.includes(`task+:${g.id}`)) return true
  if (open.includes(`task-:${g.id}`)) return false
  return ['working', 'waiting'].includes(taskState(g).word)
}

/** What a session's row says in words: never the tool it is running. */
function noteOf(a: LiveAgent): string {
  const result = plain(firstSentence(prose(a.resultSummary)))
  const said = plain(a.said ?? '')
  const goal = plain(firstSentence(prose(a.goal)))
  return a.state === 'working' ? said || goal : result || said || goal
}

/** The rows under an open project: its tasks, and under each open one its agents. */
function childrenOf(p: Proj, k: Kind, sessions: LiveAgent[], main: LiveAgent | undefined, open: string[]): Item[] {
  const row = (id: string, name: string, st: ReturnType<typeof agentState>, tool: string | undefined, level: string, note: string, since: number, count = ''): Item => ({
    id,
    mark: st.mark,
    color: st.color,
    bold: st.word === 'working',
    // finished ones step back, so the working one stands out
    dim: ['done', 'failed', 'idle'].includes(st.word),
    words: true,
    project: p,
    kind: k,
    cells: {
      name: { text: name },
      state: { text: st.word, color: st.color },
      ...toolCells(tool),
      level: { text: level },
      count: { text: count },
      note: { text: note },
      age: { text: age(since) },
    },
  })
  const sessionRow = (a: LiveAgent): Item => ({
    ...row(
      `${p.name}/${a.sessionId}`,
      a.role,
      agentState(a),
      a.tool,
      a.level,
      noteOf(a),
      a.state === 'working' ? a.turnAt || a.startedAt : a.lastAt || a.startedAt,
    ),
    agent: a,
    main: a === main,
  })
  const helperRow = ({ a, h }: { a: LiveAgent; h: Helper }): Item => ({
    // a helper runs inside its session, on that session's tool
    ...row(`${p.name}/${a.sessionId}/${h.id}`, h.role, helperState(h), a.tool, '', plain(h.what), h.state === 'working' ? h.startedAt : h.lastAt),
    agent: a,
    helper: h,
  })

  const groups = tasksOf(p.name, sessions)
  return groups.flatMap((g, i) => {
    const under = { parent: p.name, depth: 1 as const, last: i === groups.length - 1 }
    // an own session with no helpers needs no row of its own above it
    if (!g.taskId && !g.helpers.length) return [{ ...sessionRow(g.sessions[0]!), ...under }]
    const st = taskState(g)
    const busy = working(g)
    const shown = isTaskOpen(g, open)
    const agentsText = plural(sizeOf(g), 'agent')
    const since = busy
      ? Math.max(...g.sessions.map(a => a.turnAt || a.startedAt), ...(g.sessions.length ? [] : g.helpers.map(x => x.h.startedAt)))
      : Math.max(...g.sessions.map(a => a.lastAt || a.startedAt), ...g.helpers.map(x => x.h.lastAt))
    const head: Item = {
      ...row(g.id, `${shown ? '▾' : '▸'} ${g.title}`, st, (g.sessions[0] ?? g.helpers[0]?.a)?.tool, g.sessions[0]?.level ?? '', `${agentsText}${busy ? ` · ${busy} working` : ''}`, since, agentsText),
      ...under,
      task: g,
      // a narrow panel has no NOTE column: the count says who is busy
      narrowCount: busy ? `${busy}/${sizeOf(g)} busy` : agentsText,
      expandable: true,
      open: shown,
    }
    // a narrow note says who is busy rather than cutting the sentence
    head.cells['note'] = { text: '', tail: head.cells['note']!.text, brief: busy ? `${busy} working` : agentsText }
    if (!shown) return [head]
    const kids = [...g.sessions.map(sessionRow), ...g.helpers.map(helperRow)]
    return [
      head,
      ...kids.map((r, j) => ({ ...r, parent: g.id, depth: 2 as const, last: j === kids.length - 1, lastAbove: under.last })),
    ]
  })
}

/** `open` holds `proj:<name>` for every project whose tasks show, and `task+:` or `task-:` with a task
 * row's id once the owner has opened or closed it. */
export function itemsOf(tab: string, data: Data, seen: Record<string, number>, open: string[] = []): Item[] {
  const { agents, lists } = data
  if (tab === 'ledger') {
    const ids = rowIds(lists.ledger)
    return lists.ledger.map((c, i) => {
      const [day = '', time = '', , project = '', level = '', , event = '', outcome = ''] = c
      const look = ledgerLook(event, outcome)
      return {
        id: ids[i]!,
        mark: look.mark,
        color: look.color,
        row: c,
        cells: {
          ...whenCells(day, time),
          project: { text: project },
          lv: { text: level },
          event: { text: event, color: look.color },
          outcome: { text: flat(outcome) },
        },
      }
    })
  }
  if (tab === 'queue') {
    const ids = rowIds([...lists.queue].reverse()).reverse()
    return lists.queue.map((c, i) => {
      const [at = '', project = '', level = '', , reason = ''] = c
      const [day = '', time = ''] = at.split(' ')
      return {
        id: ids[i]!,
        mark: LOOK.idle.mark,
        row: c,
        cells: {
          ...whenCells(day, time),
          project: { text: project },
          lv: { text: level },
          reason: { text: flat(reason) },
        },
      }
    })
  }
  const g = grouped(data)
  if (tab === 'questions') {
    return g.needs.map(p => {
      const look = p.status === 'failed' ? LOOK.failed : LOOK.needs
      return {
        id: p.name,
        mark: look.mark,
        color: look.color,
        project: p,
        kind: 'needs' as Kind,
        cells: {
          project: { text: p.name },
          ...toolCells(p.tool),
          question: { text: withoutState(firstSentence(prose(questionOf(p)))) },
          age: { text: age(p.resultAt || taskStart(p.taskId)) },
        },
      }
    })
  }
  return (['needs', 'running', 'review', 'idle', 'other'] as Kind[]).flatMap(k =>
    g[k].flatMap(p => {
      const ag = mainAgent(agents, p.name)
      const st = stateOf(p, k)
      const sessions = sessionsOf(agents, p.name)
      const groups = tasksOf(p.name, sessions)
      const tasks = groups.filter(g => g.taskId)
      const count = groups.reduce((n, g) => n + sizeOf(g), 0)
      const busy = groups.reduce((n, g) => n + working(g), 0)
      // tasks are counted; with only the owner's own sessions, the agents are
      const total = tasks.length ? plural(tasks.length, 'task') : plural(count, 'agent')
      const busyTotal = tasks.length ? tasks.filter(g => working(g) > 0).length : busy
      const turnAt = ag?.turnAt || ag?.startedAt || taskStart(p.taskId)
      const task = p.task === '-' ? '' : plain(p.task)
      // a waiting row shows its question; otherwise the task and who is on it
      let note: Cell = { text: '' }
      if (k === 'needs') note = { text: flat(withoutState(firstSentence(prose(questionOf(p))))) }
      else if (count)
        note = { text: '', tail: `${total}${busyTotal ? ` · ${busyTotal} working` : ''}`, brief: busyTotal ? `${busyTotal} working` : total }
      else if (k === 'running') note = { text: task || 'working' }
      else if (k === 'review') note = { text: plain(firstSentence(prose(p.nextStep))) || plain(firstSentence(prose(p.summary || p.task))) }
      const isOpen = count > 0 && open.includes(`proj:${p.name}`)
      const head: Item = {
        id: p.name,
        mark: st.mark,
        color: st.color,
        dim: ['idle', 'stopped', 'dormant'].includes(st.word) && !busy,
        bold: k === 'review' && p.resultAt > (seen[p.name] ?? 0),
        project: p,
        kind: k,
        expandable: count > 0,
        open: isOpen,
        cells: {
          name: { text: `${count ? (isOpen ? '▾ ' : '▸ ') : '  '}${p.name}` },
          state: { text: st.word, color: st.color },
          ...toolCells(p.tool),
          level: { text: p.level === '-' ? '' : p.level },
          count: { text: count ? total : '' },
          note,
          age: { text: k === 'running' ? age(turnAt) : age(p.resultAt || taskStart(p.taskId)) },
        },
      }
      return isOpen ? [head, ...childrenOf(p, k, sessions, ag, open)] : [head]
    }),
  )
}

export type Sel = { id: string; index: number }

/** The selected row: by identity, or the nearest place once it is gone. -1 in an empty list. */
export function indexOf(items: Item[], sel: Sel | undefined): number {
  if (!items.length) return -1
  if (!sel) return 0
  const i = items.findIndex(x => x.id === sel.id)
  return i >= 0 ? i : Math.min(sel.index, items.length - 1)
}

// ---- columns -------------------------------------------------------------------------

/** `width` 0 takes what is left. */
export type Col = { key: string; head: string; width: number; right?: boolean }

/** A row's prefix: the selection bar, a space, the glyph, a space. */
export const PREFIX = 4

const col = (key: string, head: string, width = 0, right = false): Col => ({ key, head, width, right })

/** The line that hangs a row under its project or task; the name column gives up the room, so the other
 * columns stay under the project's. A narrow panel starts further left and indents less. */
export function treeOf(item: Item, W: number): string {
  if (!item.depth) return ' '
  const narrow = W < 60
  const lead = narrow ? ' ' : '   '
  const end = `${item.last ? '└─' : '├─'} `
  return item.depth === 1 ? lead + end : `${lead}${item.lastAbove ? ' ' : '│'}${narrow ? ' ' : '     '}${end}`
}

/** `longest` is the longest project name shown: its column grows for it while the text beside it keeps room.
 * `tree`: rows of a tree show, which need a wider name column. */
export function columnsOf(tab: string, W: number, longest = 0, tree = false, longestTool = 0): Col[] {
  const band = W < 60 ? 0 : W < 84 ? 1 : 2
  const pick = <T,>(narrow: T, medium: T, wide: T): T => [narrow, medium, wide][band]!
  const grow = (least: number, most: number) => Math.max(least, Math.min(most, longest))
  const project = (w: number) => col('project', 'PROJECT', w)
  const lv = col('lv', 'LV', 2)
  const ageCol = col('age', 'AGE', 4, true)
  const state = col('state', 'STATE', 7)
  // the full name where the text beside it keeps room, else the mark, which the count line above names
  const tool = (full: boolean, name = 13) => (full ? col('tool', 'TOOL', name) : col('toolMark', '', 1))
  const toolW = Math.max(13, longestTool)
  const when = col(band === 0 ? 'whenShort' : 'when', 'WHEN', pick(5, 11, 11))
  let cols: Col[]
  switch (tab) {
    case 'ledger':
      cols = pick(
        [when, project(0), col('event', 'EVENT', 13)],
        [when, project(grow(16, 18)), col('event', 'EVENT', 13), col('outcome', 'OUTCOME')],
        [when, project(grow(22, 28)), lv, col('event', 'EVENT', 14), col('outcome', 'OUTCOME')],
      )
      break
    case 'queue':
      cols = pick(
        [when, project(0), lv],
        [when, project(grow(16, 20)), lv, col('reason', 'REASON')],
        [when, project(grow(22, 38)), lv, col('reason', 'REASON')],
      )
      break
    case 'questions':
      // narrow: the question needs the room more than its age does
      cols = pick(
        [project(grow(9, 14)), col('question', 'QUESTION'), tool(false)],
        [project(grow(18, 20)), col('question', 'QUESTION'), tool(W >= 70, toolW), ageCol],
        [project(grow(22, 38)), col('question', 'QUESTION'), tool(true, toolW), ageCol],
      )
      break
    default: {
      if (band === 0) {
        // in a narrow tree the mark alone says the state; the full tool name takes the count's place
        const named = W >= 40
        cols = [col('name', 'PROJECT'), ...(tree || named ? [] : [state]), tool(named, toolW), ageCol]
        break
      }
      const level = W >= 84 ? [col('level', 'LEVEL', 5)] : []
      const before = [state, ...level, tool(true, toolW), ageCol]
      // what the name and the note share
      const room = W - PREFIX - before.reduce((n, c) => n + c.width + 2, 0) - 2
      const most = tree && band === 1 ? 27 : band === 1 ? 24 : 38
      const least = band === 1 ? 16 : 22
      // task titles in a tree need the room more than the note does
      const name = grow(least, Math.max(least, Math.min(most, room - (tree ? 10 : 19))))
      // too little left for a note: the count stands for it
      const rest = room - name >= 10 ? col('note', 'NOTE') : col('count', 'AGENTS', 8)
      cols = [col('name', 'PROJECT', rest.width ? 0 : name), state, ...level, tool(true, toolW), rest, ageCol]
    }
  }
  // very narrow: the glyph says the state, its word goes
  if (W < 34) cols = cols.filter(c => !['state', 'status', 'event'].includes(c.key))
  const taken = PREFIX + cols.reduce((n, c) => n + c.width, 0) + 2 * (cols.length - 1)
  return cols.map(c => (c.width ? c : { ...c, width: Math.max(4, W - taken) }))
}

// ---- detail views --------------------------------------------------------------------

/** One row under a detail's actions: a button, the reason one is unavailable, or the confirm prompt. */
export type CloseLine =
  | { t: 'button'; key: 'x' | 'f'; text: string }
  | { t: 'note'; text: string }
  | { t: 'prompt'; text: string }
  | { t: 'answer'; id: string }

/** What `unigent close <project> --list` printed, by session id. */
export function parseClosable(out: string): Record<string, Closable> {
  const found: Record<string, Closable> = {}
  for (const line of out.split('\n')) {
    const [id, may, done, why = ''] = line.split('\t')
    if (id && may && done) found[id] = { ok: may === 'yes', done: done === 'yes', why: why.trim() }
  }
  return found
}

/** The finished sessions of a project that may be closed, the one of the open row last: its detail goes with it. */
export function finishedOf(agents: LiveAgent[], project: string, known: Record<string, Closable>, last?: string) {
  return agents
    .filter(a => a.project === project && known[a.id]?.ok && known[a.id]?.done)
    .sort((a, b) => Number(a.id === last) - Number(b.id === last))
    .map(a => ({ id: a.id, label: labelOf(a, agents) }))
}

/** The close rows of a detail. `known` is undefined until unigent has answered. */
export function closeLines(
  d: Detail,
  agents: LiveAgent[],
  known: Record<string, Closable> | undefined,
  closing: Closing | null,
  width: number,
): CloseLine[] {
  if (!d.closeOne && !d.closeAll && !d.closeTask) return []
  const note = (text: string): CloseLine[] => wrapLines(text, width).map(t => ({ t: 'note', text: t }))
  if (closing) {
    const head = closing.queue[0]!
    if (closing.busy) return note(`closing ${head.label}…`)
    const nth = closing.total > 1 ? ` (${closing.total - closing.queue.length + 1} of ${closing.total})` : ''
    return [
      ...wrapLines(`Close ${head.label}?${nth}`, width).map(t => ({ t: 'prompt' as const, text: t })),
      { t: 'answer', id: head.id },
    ]
  }
  if (!known) return note('checking what can be closed…')
  const out: CloseLine[] = []
  if (d.closeTask) {
    const { sessions } = d.closeTask
    const n = sessions.filter(a => known[a.id]?.ok).length
    if (n) out.push({ t: 'button', key: 'x', text: `Close all agents of this task (${n})` })
    // every session that stays says why
    for (const a of sessions)
      if (!known[a.id]?.ok) out.push(...note(`Stays open: ${a.role}, ${known[a.id]?.why || 'not a unigent task session'}`))
  }
  if (d.closeOne) {
    const at = known[d.closeOne.id]
    if (at?.ok) out.push({ t: 'button', key: 'x', text: 'Close session' })
    else out.push(...note(`Close session unavailable: ${at?.why || 'not a unigent task session'}`))
  }
  if (d.closeAll) {
    const n = finishedOf(agents, d.closeAll, known).length
    if (n) out.push({ t: 'button', key: 'f', text: `Close finished sessions (${n})` })
    else out.push(...note('Close finished sessions unavailable: none is finished and idle'))
  }
  return out
}

/** Words wrapped to `width` cells; a word longer than a line is broken. */
export function wrapLines(text: string, width: number): string[] {
  const out: string[] = []
  for (const source of text.split('\n')) {
    let line = ''
    for (const word of source.split(' ').filter(Boolean)) {
      const next = line ? `${line} ${word}` : word
      if ([...next].length <= width) {
        line = next
        continue
      }
      // a long word (a path) fills the line it starts on instead of leaving it half empty
      const long = [...word].length > width
      if (line && !long) out.push(line)
      let rest = [...(long ? next : word)]
      while (rest.length > width) {
        out.push(rest.slice(0, width).join(''))
        rest = rest.slice(width)
      }
      line = rest.join('')
    }
    if (line) out.push(line)
  }
  return out
}

export type Part =
  /** text under a heading; `cut` 1 is shortened first, 3 last, 0 never */
  | { t: 'prose'; label: string; text: string; cut: 0 | 1 | 2 | 3 }
  /** a short value beside its label */
  | { t: 'field'; label: string; value: string; color?: string }
  /** the options, the answer field and the approval copy: never cut */
  | { t: 'ask' }

export type Detail = {
  title: string
  status: Cell
  parts: Part[]
  project?: Proj
  agent?: LiveAgent
  actions: ('chat' | 'peek' | 'pause')[]
  /** the session this detail may close: opened from its row */
  closeOne?: LiveAgent
  /** the project whose finished sessions this detail may close */
  closeAll?: string
  /** the task whose sessions this detail may close, one question each */
  closeTask?: { project: string; sessions: LiveAgent[] }
  ask?: { question: string; options: { letter: string; label: string }[]; approval: boolean }
}

/** Readable prose that keeps its line breaks; a table's rows become "a · b" lines. */
function verbatim(s: string): string {
  return s
    .split('\n')
    .filter(l => !/^\s*\|[\s|:-]+$/.test(l))
    .map(l => (/^\s*\|/.test(l) ? l.split('|').map(c => c.trim()).filter(Boolean).join(' · ') : l))
    .join('\n')
    .replace(/\*\*|`/g, '')
}
const paragraphs = (s: string) => basenames(verbatim(s))
/** Files are hard-wrapped: join the lines of a paragraph, so it wraps to the pane instead. */
const reflow = (s: string) => paragraphs(s.replace(/(?<!\n)\n(?!\n|\s*(?:[-*•|]|\d+[.)])\s)[ \t]*/g, ' '))

const stamp = (ms: number) => {
  const d = new Date(ms)
  return ms ? `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')} · ${age(ms)} ago` : ''
}

const stampDay = (ms: number) => {
  if (!ms) return ''
  const d = new Date(ms)
  const two = (n: number) => String(n).padStart(2, '0')
  return `${two(d.getMonth() + 1)}-${two(d.getDate())} ${two(d.getHours())}:${two(d.getMinutes())} · ${age(ms)} ago`
}

export function detailOf(tab: string, item: Item, data: Data): Detail {
  const field = (label: string, value: string, color?: string): Part => ({ t: 'field', label, value, color })
  const prosePart = (label: string, text: string, cut: 0 | 1 | 2 | 3): Part => ({ t: 'prose', label, text, cut })
  const present = (parts: Part[]) =>
    parts.filter(p => (p.t === 'field' ? p.value !== '' && p.value !== '-' : p.t !== 'prose' || p.text !== ''))
  const reach = (ag: LiveAgent | undefined): Detail['actions'] => (ag ? ['chat', 'peek'] : [])

  const runFields = (r: Run): Part[] => [field('MODEL', `${modelName(r) || 'unknown'} · effort ${r.effort || 'unknown'}`)]

  // a task's details: what it was asked, where it stands and who is on it
  if (item.task) {
    const g = item.task
    const st = taskState(g)
    const lead = g.sessions[0]
    const doc = data.docs?.[`${item.project!.name}/${g.taskId}`]
    // a follow-up turn answers in the transcript without rewriting result.md: the newer one counts
    const said = !!lead?.resultSummary && lead.lastAt > (doc?.resultAt ?? 0)
    const status = (said ? lead!.resultStatus : doc?.resultStatus) || lead?.resultStatus || ''
    const summary = (said ? lead!.resultSummary : doc?.resultSummary) || lead?.resultSummary || ''
    const started = taskStart(g.taskId) || Math.min(...g.sessions.map(a => a.startedAt))
    const updated = Math.max(
      doc?.resultAt ?? 0,
      ...g.sessions.map(a => a.lastAt || a.startedAt),
      ...g.helpers.map(x => x.h.lastAt),
    )
    const level = lead?.level || data.lists.ledger.find(c => c[2] === g.taskId && c[3] === item.project!.name)?.[4] || ''
    const who = [
      ...g.sessions.map(a => {
        const at = agentState(a)
        return `${at.mark} ${a.role} ${a.id} · ${runWords(a)} · ${at.word}`
      }),
      ...g.helpers.map(({ h }) => {
        const at = helperState(h)
        return `${at.mark} ${h.role} · ${runWords(h)} · ${at.word}${h.what ? ` · ${flat(h.what)}` : ''}`
      }),
    ]
    return {
      title: item.project!.name,
      status: { text: `${st.mark} ${st.word}`, color: st.color },
      actions: [],
      closeTask: g.sessions.length ? { project: item.project!.name, sessions: g.sessions } : undefined,
      parts: present([
        field('TASK ID', g.taskId),
        field('LEVEL', level),
        field('TOOL', toolText((lead ?? g.helpers[0]?.a)?.tool)),
        field('STATUS', st.word, st.color),
        field('STARTED', stampDay(started)),
        field('UPDATED', stampDay(updated)),
        prosePart('QUESTION', status.startsWith('needs') ? reflow(doc?.question || summary) : '', 3),
        prosePart('GOAL', reflow(doc?.goal || lead?.goal || g.title), 3),
        prosePart('DONE WHEN', reflow(doc?.doneWhen ?? ''), 1),
        prosePart('RESULT', [status && `Status: ${status}`, reflow(summary)].filter(Boolean).join('\n'), 2),
        prosePart('AGENTS', who.join('\n'), 0),
      ]),
    }
  }

  // a helper, or a session that does not speak for its project
  if (item.helper) {
    const h = item.helper
    const a = item.agent!
    const st = helperState(h)
    return {
      title: a.project,
      status: { text: `${st.mark} ${h.role} · ${st.word}`, color: st.color },
      agent: a,
      actions: ['chat', 'peek'],
      parts: present([
        prosePart('TASK GIVEN', prose(h.what), 3),
        ...runFields(h),
        field('TOOL', toolText(a.tool)),
        field('STARTED', stamp(h.startedAt)),
        field('LAST WRITE', stamp(h.lastAt)),
        field('STARTED BY', labelOf(a, data.agents)),
      ]),
    }
  }
  if (item.depth && item.agent && !item.main) {
    const a = item.agent
    const st = agentState(a)
    const working = a.state === 'working'
    // with no task session there is no lead row to open the project from, so its facts show here; no
    // answer field, which would reply to the registry's session and not to this one
    const own = item.project && !mainAgent(data.agents, a.project) ? item.project : undefined
    return {
      title: a.project,
      status: { text: `${st.mark} ${a.role} · ${st.word}`, color: st.color },
      agent: a,
      closeOne: a,
      actions: working && a.role === 'lead' ? ['chat', 'peek', 'pause'] : ['chat', 'peek'],
      parts: present([
        prosePart('GOAL', prose(a.goal), 3),
        prosePart(working ? 'DOING NOW' : 'LAST SAID', working ? activityWords(a.last) : prose(a.last), 3),
        prosePart('RESULT', paragraphs(a.resultSummary), 1),
        prosePart('NEXT STEP', paragraphs(a.resultNext), 2),
        ...runFields(a),
        field('LEVEL', a.level),
        field('TOOL', toolText(a.tool)),
        field('TASK', a.taskId),
        field('STARTED', stamp(a.startedAt)),
        ...(own
          ? [
              prosePart('PROJECT SUMMARY', paragraphs(own.summary), 1),
              prosePart('PROJECT NEXT STEP', paragraphs(own.nextStep), 2),
              field('BRANCH', own.branch),
              // the session's own level and tool are above
              ...registryFields(own).filter(p => p.t !== 'field' || !['LEVEL', 'TOOL'].includes(p.label)),
            ]
          : []),
      ]),
    }
  }
  if (tab === 'ledger') {
    const [day = '', time = '', taskId = '', project = '', level = '', model = '', event = '', outcome = ''] = item.row!
    return {
      title: project,
      status: { text: `${item.mark} ${event}`, color: item.color },
      actions: [],
      parts: present([
        field('DATE', `${day} ${time}`),
        field('TASK', taskId),
        field('LEVEL', level),
        field('MODEL', model),
        prosePart('OUTCOME', outcome === '-' ? '' : outcome, 1),
      ]),
    }
  }
  if (tab === 'queue') {
    const [at = '', project = '', level = '', brief = '', reason = ''] = item.row!
    return {
      title: project,
      status: { text: `${item.mark} queued` },
      actions: [],
      parts: present([
        field('QUEUED', at),
        field('LEVEL', level),
        prosePart('BRIEF', brief, 2),
        prosePart('REASON', reason, 1),
      ]),
    }
  }

  // a project, from the Projects or the Questions view
  const p = item.project!
  const k = item.kind ?? 'idle'
  const ag = mainAgent(data.agents, p.name)
  const st = stateOf(p, k)
  const asking = k === 'needs'
  const question = asking ? questionOf(p) : ''
  const running = k === 'running'
  const turnAt = ag?.turnAt || ag?.startedAt || taskStart(p.taskId)
  const when = running ? age(turnAt) : age(p.resultAt || taskStart(p.taskId))
  const budget = BUDGET_MIN[p.level] ?? 0
  const actions = reach(ag)
  if (running && tab === 'projects') actions.push('pause')
  return {
    title: p.name,
    status: { text: [`${st.mark} ${st.word}`, when].join(' ').trim(), color: st.color },
    project: p,
    agent: ag,
    actions,
    closeOne: item.agent,
    closeAll: ag ? p.name : undefined,
    ask: asking
      ? { question, options: optionsOf(question), approval: /unigent approve|signed approval/i.test(question) }
      : undefined,
    parts: present([
      // whole paths: the owner decides from this text
      prosePart('QUESTION', verbatim(question), 3),
      ...(asking ? [{ t: 'ask' } as Part] : []),
      prosePart('NOW', running ? activityWords(ag?.state === 'working' ? ag.last : '') || 'working' : '', 2),
      prosePart('SUMMARY', question && p.summary === question ? '' : paragraphs(p.summary) || (asking || running ? '' : 'no result yet'), 1),
      prosePart('NEXT STEP', paragraphs(p.nextStep), 2),
      // opened from a session's row: that is the session's page too
      ...(item.agent ? runFields(item.agent) : []),
      field('BRANCH', p.branch),
      field('TURN', running && budget ? `${age(turnAt)} of ${budget}m` : ''),
      ...registryFields(p),
    ]),
  }
}

/** What the registry knows about a project: last in a detail, so a short pane gives these up first. */
function registryFields(p: Proj): Part[] {
  const field = (label: string, value: string): Part => ({ t: 'field', label, value })
  return [
    field('LAST TASK', flat(p.task)),
    field('BASE', p.base),
    field('LEVEL', p.level),
    field('TOOL', `${toolText(p.tool)}${p.tool && p.tool !== 'claude' ? ' · live messaging not supported' : ''}`),
    field('TASK ID', p.taskId),
    field('SESSION', p.session),
    field('PATH', p.path),
  ]
}

const BUDGET_MIN: Record<string, number> = { L0: 10, L1: 30, L2: 45, L3: 90 }

/** The label column of a detail's short values. */
export const LABEL_W = 11

export type Line =
  | { t: 'blank' }
  | { t: 'head'; text: string }
  | { t: 'text'; text: string }
  | { t: 'field'; label: string; value: string; color?: string }
  | { t: 'ask' }

/**
 * A detail's lines inside `room` rows. `fixed` is what the ask block and the actions take. When the
 * text is too long, the summary goes first, then the next step, then the question; the "more" button
 * this returns costs a row of its own (`gap`: and a blank one), and `expanded` shows everything. `rows`
 * is the height when not expanded: over `room` when the ask block alone is too tall.
 */
export function layoutDetail(parts: Part[], W: number, room: number, fixed: { ask: number; actions: number }, expanded: boolean) {
  const bodies = parts.map(p =>
    p.t === 'prose' ? wrapLines(p.text, W - 2) : p.t === 'field' ? wrapLines(p.value, W - 2 - LABEL_W) : [],
  )
  const keep = bodies.map(b => b.length)
  let spaced = true

  const build = (): Line[] => {
    const out: Line[] = []
    let last = ''
    parts.forEach((p, i) => {
      if (p.t !== 'ask' && !keep[i]) return
      // short values sit together; every other block starts after a blank line
      if (spaced && out.length && !(p.t === 'field' && last === 'field')) out.push({ t: 'blank' })
      last = p.t
      if (p.t === 'ask') return void out.push({ t: 'ask' })
      const shown = bodies[i]!.slice(0, keep[i])
      if (keep[i]! < bodies[i]!.length) {
        const end = [...shown[shown.length - 1]!].slice(0, W - 3).join('')
        shown[shown.length - 1] = `${end.replace(/[\s.,;:]+$/, '')}…`
      }
      if (p.t === 'prose') {
        out.push({ t: 'head', text: p.label })
        for (const text of shown) out.push({ t: 'text', text })
      } else {
        shown.forEach((value, j) => out.push({ t: 'field', label: j ? '' : p.label, value, color: p.color }))
      }
    })
    return out
  }
  const cut = () => keep.some((n, i) => n < bodies[i]!.length)
  const height = () => {
    const lines = build()
    const rows = lines.reduce((n, l) => n + (l.t === 'ask' ? fixed.ask : 1), 0)
    return rows + (cut() ? (spaced ? 2 : 1) : 0) + fixed.actions
  }

  const full = build()
  if (height() <= room) return { lines: full, more: false, gap: false, rows: height() }
  const shrink = (level: number, least: number) =>
    parts.forEach((p, i) => {
      if (p.t !== 'prose' || p.cut !== level) return
      while (keep[i]! > least && height() > room) keep[i]!--
    })
  shrink(1, 1)
  shrink(2, 1)
  shrink(3, 2)
  if (height() > room) spaced = false
  shrink(1, 0)
  shrink(2, 0)
  for (let i = parts.length - 1; i >= 0; i--) if (parts[i]!.t === 'field' && height() > room) keep[i] = 0
  shrink(3, 1)
  const more = cut()
  return { lines: expanded && more ? full : build(), more, gap: more && spaced, rows: height() }
}

// ---- the title's colours -------------------------------------------------------------

/** HSL to hex, for the title's colours */
function hsl(h: number, s: number, l: number): string {
  s /= 100
  l /= 100
  const k = (n: number) => (n + h / 30) % 12
  const a = s * Math.min(l, 1 - l)
  const f = (n: number) => l - a * Math.max(-1, Math.min(k(n) - 3, 9 - k(n), 1))
  const x = (v: number) => Math.round(v * 255).toString(16).padStart(2, '0')
  return `#${x(f(0))}${x(f(8))}${x(f(4))}`
}
/** The still title's colour at column i of n: red on the left, through orange, yellow, green and cyan, to blue on the right. */
export const titleColour = (i: number, n: number): string => hsl((i / Math.max(1, n - 1)) * 240, 85, 66)

/** one colour step of the moving title, about 6.7 a second */
export const TITLE_STEP_MS = 150
/** steps a pattern stays (7.2 s), the last of them fading into the next */
export const TITLE_PATTERN_STEPS = 48
const FADE_STEPS = 10
/** steps for a colour to slide once around (5.4 s) */
const SLIDE_STEPS = 36

/** a gradient that runs through the colours and back to the first */
const loop = (stops: string[]) => (t: number) => {
  const x = t * stops.length
  const i = Math.floor(x) % stops.length
  return mix(stops[i]!, stops[(i + 1) % stops.length]!, x - Math.floor(x))
}
function mix(a: string, b: string, t: number): string {
  const part = (h: string, i: number) => parseInt(h.slice(1 + i * 2, 3 + i * 2), 16)
  const x = (i: number) => Math.round(part(a, i) + (part(b, i) - part(a, i)) * t).toString(16).padStart(2, '0')
  return `#${x(0)}${x(1)}${x(2)}`
}

export const TITLE_PATTERNS: { name: string; at: (t: number) => string }[] = [
  { name: 'rainbow', at: t => hsl(t * 360, 85, 66) },
  { name: 'sunset', at: loop(['#ffd166', '#ff8c42', '#ff5d73', '#c86bfa', '#ff5d73', '#ff8c42']) },
  { name: 'ocean', at: loop(['#3b82f6', '#22b8cf', '#5eead4', '#a5f3fc', '#38bdf8']) },
  { name: 'neon', at: loop(['#ff2bd6', '#8a5cff', '#00e5ff', '#39ff14', '#faff00']) },
  { name: 'aurora', at: loop(['#34d399', '#a7f3d0', '#22d3ee', '#818cf8', '#c084fc']) },
]

/** The moving title's colour at column i of n, `step` steps after it began. */
export function titleColourAt(step: number, i: number, n: number): string {
  // the columns cover two thirds of the gradient, which slides to the right
  const t = ((((i / n) * (2 / 3) - step / SLIDE_STEPS) % 1) + 1) % 1
  const k = Math.floor(step / TITLE_PATTERN_STEPS)
  const now = TITLE_PATTERNS[k % TITLE_PATTERNS.length]!.at(t)
  const fading = (step % TITLE_PATTERN_STEPS) - (TITLE_PATTERN_STEPS - FADE_STEPS) + 1
  return fading > 0 ? mix(now, TITLE_PATTERNS[(k + 1) % TITLE_PATTERNS.length]!.at(t), fading / (FADE_STEPS + 1)) : now
}

/** One row of the title as a Raster's `cells`: [glyph, colour, terminal background] per column. */
export function titleCells(row: string, step: number): string {
  const chars = [...row]
  const words = new Uint32Array(chars.length * 3)
  chars.forEach((ch, i) => {
    words.set([ch.codePointAt(0)!, parseInt(titleColourAt(step, i, chars.length).slice(1), 16), 0x01000000], i * 3)
  })
  return new Uint8Array(words.buffer).toBase64()
}
