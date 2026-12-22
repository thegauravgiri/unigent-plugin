import { atom, read, update } from 'claude-code'
import type { Register } from 'claude-code'

import type { Board, LiveAgent, Lists, Proj, Row, Sent } from './types'

// The live board: a pane over unigent's registry, task results and running sessions. It reads the
// owner's home and acts only through the plugin's own `unigent` command; approvals stay with
// `unigent approve`, run by the owner.

// ---- constants & state ---------------------------------------------------------

const PANE = 'unigent-board'
const AGENT_PREFIX = 'ag-'
const NO_HOME = 'unigent home not set up: run /unigent:setup'
const REVIEW_WINDOW_MS = 24 * 3600 * 1000

const board = atom(
  { plugin: 'unigent', key: 'board' } as const,
  { projects: [], queued: 0, today: 0, at: '' } as Board,
  { shape: 'board-5' },
)
const expanded = atom({ plugin: 'unigent', key: 'expanded' } as const, [] as string[], {
  shape: 'expanded-1',
})
const agents = atom({ plugin: 'unigent', key: 'agents' } as const, [] as LiveAgent[], {
  shape: 'agents-4',
})
const streams = atom(
  { plugin: 'unigent', key: 'streams' } as const,
  {} as Record<string, Row[]>,
  { shape: 'streams-2' },
)
const sent = atom({ plugin: 'unigent', key: 'sent' } as const, {} as Record<string, Sent[]>, {
  shape: 'sent-2',
})
const view = atom({ plugin: 'unigent', key: 'view' } as const, '' as string, { shape: 'view-1' })
const draft = atom(
  { plugin: 'unigent', key: 'draft' } as const,
  {} as Record<string, string>,
  { shape: 'draft-1' },
)

const seen = atom({ plugin: 'unigent', key: 'seen' } as const, {} as Record<string, number>, {
  shape: 'seen-1',
})
/** which view the board's main area shows: projects (the default), agents, registry, ledger, queue, questions */
const tab = atom({ plugin: 'unigent', key: 'tab' } as const, 'projects' as string, { shape: 'tab-1' })
/** ledger and queue rows, as cells read from their files */
const lists = atom({ plugin: 'unigent', key: 'lists' } as const, { ledger: [], queue: [] } as Lists, {
  shape: 'lists-1',
})
/** "unigent" in two rows of half blocks */
const BANNER = ['█ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀', '█▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █ ']
const BANNER_W = 27
const BUDGET_MIN: Record<string, number> = { L0: 10, L1: 30, L2: 45, L3: 90 }

// module caches: they reset on reload, and the next poll refills them
const transcriptPath = new Map<string, string>()
/** when each transcript was last written, epoch ms */
const writtenAt = new Map<string, number>()
const QUIET_MS = 120000
const goalCache = new Map<string, string>()
const prevState = new Map<string, string>()
const known = new Map<string, LiveAgent>()
const lastSeen = new Map<string, string>()
let agentsRun: Promise<void> | undefined
let busyStreams = false
let mySessionId = ''
/** true when this orchestrator itself runs as a background session (viewed through the agent view) */
let selfBackground = false
let polling = false
/** the owner's private home and user directory, set by locate() */
let home = ''
let userHome = ''

/** Start the refresh timers once per session: at start for the orchestrator, on first /unigent elsewhere. */
async function startPolling($: any) {
  if (polling) return
  polling = true
  await refreshBoard($)
  void refreshAgents($)
  $.clock.every(6000, async () => {
    await refreshBoard($)
    await refreshAgents($)
  })
  $.clock.every(2500, () => refreshStreams($))
}

// a unigent task session is named <project>-<yyyymmdd-hhmm-slug>-L<n>
const NAME_RE = /^(.+?)-(\d{8}-\d{4}-.+)-(L[0-3])$/

// ---- text helpers ------------------------------------------------------------------

function block(text: string, label: string): string {
  for (const line of text.split('\n')) {
    const t = line.trim()
    if (t.toLowerCase().startsWith(label.toLowerCase())) {
      return t.slice(label.length).replace(/^[:\s]+/, '').trim()
    }
  }
  return ''
}

/** Collapse spaces but keep line breaks (for Markdown). */
function tidy(s: string): string {
  return s
    .replace(/<[^>]+>/g, ' ')
    .split('\n')
    .map(l => l.replace(/[ \t]+/g, ' ').trimEnd())
    .join('\n')
    .replace(/\n{3,}/g, '\n\n')
    .trim()
}

/** One line, no markdown. */
function flat(s: string): string {
  return s
    .replace(/<[^>]+>/g, ' ')
    .replace(/\*\*|__|`/g, '')
    .replace(/^#+\s*/gm, '')
    .replace(/\s+/g, ' ')
    .trim()
}

function clip(s: string, n: number): string {
  const c = [...s]
  if (c.length <= n) return s
  const head = c.slice(0, Math.max(1, n - 1)).join('')
  const sp = head.lastIndexOf(' ')
  return (sp > n * 0.6 ? head.slice(0, sp) : head).replace(/[\s,;:–-]+$/, '') + '…'
}

function firstSentence(s: string): string {
  const parts = flat(s).match(/(?:[^.!?]|[.!?](?=\S))+(?:[.!?]+(?=\s|$)|$)/g) ?? []
  const good = parts.map(x => x.trim()).find(x => x.split(/\s+/).length >= 4)
  return good ?? parts[0]?.trim() ?? ''
}

/** Cut Markdown at a paragraph or table boundary, never inside a row. */
function cutMd(s: string, n: number): { text: string; more: boolean } {
  if (s.length <= n) return { text: s, more: false }
  const head = s.slice(0, n)
  const at = Math.max(head.lastIndexOf('\n\n'), head.lastIndexOf('\n'))
  return { text: (at > n * 0.4 ? head.slice(0, at) : head.replace(/\s+\S*$/, '') + '…').trimEnd(), more: true }
}

/** Plain words for the errors a send can hit; raw text stays available. */
function friendly(why: string): string {
  if (/ENOENT|No such file|not found/i.test(why) && /unigent/i.test(why)) return "not sent: the panel can't run unigent"
  if (/no session|not running|gone|no one by that name|nobody/i.test(why))
    return 'the agent session has ended; send again to start a new turn'
  if (/timed? ?out/i.test(why)) return 'unigent took too long to answer; try again'
  return why ? clip(why, 120) : 'not delivered'
}

function stripRelay(s: string): string {
  return s
    .replace(/^Another Claude session sent a message:\s*/i, '')
    .replace(/^\([^)]*relayed by the orchestrator\):\s*/i, '')
    .replace(/^(Reply|Follow-up|Message) from the owner[^:]*:\s*/i, '')
    .replace(/Context checked by the orchestrator[\s\S]*$/i, '')
    .replace(/\s*Continue the task under the same brief and rules\.?\s*$/i, '')
    .trim()
}

function short(s: string): string {
  const out = s.replace(/\/[^\s'"]*\/\.claude\/worktrees\/[^/\s'"]+\/?/g, './')
  // an empty separator would split every character
  return userHome ? out.split(userHome).join('~') : out
}

function age(ms: number): string {
  if (!ms) return ''
  const s = Math.max(0, (Date.now() - ms) / 1000)
  if (s < 60) return `${Math.floor(s)}s`
  if (s < 3600) return `${Math.floor(s / 60)}m`
  if (s < 86400) return `${Math.floor(s / 3600)}h`
  return `${Math.floor(s / 86400)}d`
}

/** "HH:MM" seen today (or yesterday, if that is in the future) as epoch ms. */
function clockToday(hm: string): number {
  const m = /^(\d{2}):(\d{2})$/.exec(hm)
  if (!m) return 0
  const d = new Date()
  d.setHours(+m[1]!, +m[2]!, 0, 0)
  if (d.getTime() > Date.now() + 60000) d.setDate(d.getDate() - 1)
  return d.getTime()
}

/** A running agent's activity for the board: the tool's own words, never a raw shell line. */
function activityWords(line: string): string {
  let s = line.replace(/^[A-Za-z_]+ · /, '')
  s = s.replace(/\/[^\s]*\//g, '').replace(/\s*[|;&]{1,2}.*$/, '').replace(/\s+-{1,2}[a-z][\w-]*/gi, '')
  return s.trim()
}

/** Paths become their file name: `.agent/tasks/x/handoff.md` → `handoff.md`. */
function basenames(s: string): string {
  return s.replace(/(?:[\w.~-]+\/)+([\w.-]+\.[a-z]{1,5})\b/gi, '$1')
}

function taskStart(taskId: string): number {
  const m = /^(\d{4})(\d{2})(\d{2})-(\d{2})(\d{2})/.exec(taskId)
  if (!m) return 0
  return new Date(+m[1]!, +m[2]! - 1, +m[3]!, +m[4]!, +m[5]!).getTime()
}

function hhmm(iso: unknown): string {
  if (typeof iso !== 'string' || !iso) return ''
  const d = new Date(iso)
  if (isNaN(d.getTime())) return ''
  return `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
}

function toolLine(name: string, input: any): string {
  const i = input ?? {}
  if (typeof i.description === 'string' && i.description.trim()) return `${name} · ${flat(i.description)}`
  const arg = i.command ?? i.file_path ?? i.path ?? i.pattern ?? i.query ?? i.url ?? i.prompt ?? ''
  let s = typeof arg === 'string' ? arg : JSON.stringify(arg)
  s = short(s).split('\n')[0] ?? ''
  s = s
    .replace(/^\s*cd\s+[^&;]*(&&|;)\s*/, '')
    .replace(/^\s*(date|set -[a-z]+)\s*;\s*/, '')
    .replace(/\bssh\s+(-\S+\s+(\S+=\S+\s+)?)*/, 'ssh ')
  return `${name} · ${flat(s)}`
}

function parseRows(jsonl: string, max: number): Row[] {
  const rows: Row[] = []
  for (const line of jsonl.split('\n')) {
    if (!line.startsWith('{')) continue
    let o: any
    try {
      o = JSON.parse(line)
    } catch {
      continue
    }
    const t = o?.type
    if (t !== 'assistant' && t !== 'user') continue
    const ts = hhmm(o?.timestamp)
    const c = o?.message?.content
    const who: Row['kind'] = t === 'assistant' ? 'text' : 'you'
    if (typeof c === 'string') {
      const txt = tidy(c)
      if (txt) rows.push({ kind: who, text: txt, ts })
      continue
    }
    if (!Array.isArray(c)) continue
    for (const b of c) {
      if (b?.type === 'text' && typeof b.text === 'string' && b.text.trim()) {
        rows.push({ kind: who, text: tidy(b.text), ts })
      } else if (b?.type === 'tool_use') {
        rows.push({ kind: 'tool', text: toolLine(String(b.name ?? 'tool'), b.input), ts })
      } else if (b?.type === 'tool_result') {
        const r = b.content
        const txt =
          typeof r === 'string'
            ? r
            : Array.isArray(r)
              ? r.map((x: any) => (x?.type === 'text' ? String(x.text ?? '') : '')).join(' ')
              : ''
        rows.push({ kind: 'result', text: clip(flat(short(txt)), 300), ts, isError: b.is_error === true })
      }
    }
  }
  return rows.slice(-max)
}

/** What a running agent is doing now: its latest tool call, never an old result. */
function doingOf(rows: Row[]): string {
  const last = [...rows].reverse().find(x => x.kind === 'tool' || x.kind === 'text' || x.kind === 'you')
  if (!last || last.kind === 'you') return 'thinking…'
  if (last.kind === 'tool') return last.text
  if (/^(#\s*Task result|Status:)/im.test(last.text.slice(0, 80))) return 'writing its result…'
  return firstSentence(last.text)
}

/** One short line for the board: what the agent is doing or concluded. */
function activityOf(rows: Row[]): string {
  const last = [...rows].reverse().find(x => x.kind === 'text' || x.kind === 'tool')
  if (!last) return ''
  if (last.kind === 'tool') return last.text
  const st = block(last.text, 'Status')
  if (st) {
    const sum = block(last.text, 'Summary')
    return `${st}${sum ? ': ' + firstSentence(sum) : ''}`
  }
  return firstSentence(last.text)
}

function parseLive(out: string): { to: string; message: string } {
  let to = ''
  const msg: string[] = []
  let inMsg = false
  for (const raw of out.split('\n')) {
    if (/^\s*then,/.test(raw)) {
      inMsg = false
      continue
    }
    const mTo = /^\s*to:\s*(.+)$/.exec(raw)
    if (mTo && !inMsg && !to) {
      to = (mTo[1] ?? '').trim()
      continue
    }
    const mMsg = /^\s*message:\s*(.*)$/.exec(raw)
    if (mMsg && !inMsg) {
      inMsg = true
      msg.push(mMsg[1] ?? '')
      continue
    }
    if (inMsg) msg.push(raw.replace(/^\s{2}/, ''))
  }
  return { to, message: msg.join('\n').trim() }
}

/** Options a question offers as (A) (B) …, each with a short label taken from the text. */
function optionsOf(q: string): { letter: string; label: string }[] {
  const text = flat(q)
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
    const afterLabel = /^\s*[:\-–]?\s*([^()?.;]{3,60})/.exec(after)?.[1] ?? ''
    const beforeLabel = (before.split(/[?.;:]|\bor\b|,/).pop() ?? '').trim()
    const useBefore = /^\s*(or\b|[?.,;]|$)/.test(after) && beforeLabel.length >= 3
    let label = (useBefore ? beforeLabel : afterLabel || beforeLabel).trim()
    label = label.replace(/^(should|do|does|is|are)\s+/i, '').replace(/\s+(or|and)$/i, '')
    out.push({ letter, label: clip(label, 34) })
    prevEnd = m.index + m[0].length
  }
  return out.length >= 2 ? out : []
}

// ---- reading unigent's state -----------------------------------------------------

/** The private home, found the way scripts/paths.py finds it; '' when not set up. Read again on every
 * refresh, so running /unigent:setup needs no reload. */
async function locate($: any): Promise<string> {
  userHome = (await $.env.get('HOME')) || (await $.env.get('USERPROFILE')) || ''
  let h: string = (await $.env.get('UNIGENT_HOME')) || ''
  try {
    if (!h && userHome) h = String(await $.fs.read(`${userHome}/.config/unigent/home`)).trim()
    if (h && !(await $.fs.exists(`${h}/registry.md`))) h = ''
  } catch {
    h = ''
  }
  return (home = h)
}

/** Run the plugin's own `unigent`. Through bash, so it also starts on Windows (Git Bash). */
async function unigent($: any, args: string[], timeoutMs: number): Promise<any> {
  return $.process.run(['bash', `${$.plugin.root}/bin/unigent`, ...args], { cwd: home, timeoutMs })
}

async function readResult($: any, path: string, taskId: string): Promise<Partial<Proj>> {
  if (!path || !taskId || taskId === '-') return {}
  const f = `${path}/.git/unigent/tasks/${taskId}/result.md`
  try {
    const r: string = await $.fs.read(f)
    let at = 0
    try {
      at = (await $.fs.stat(f)).mtimeMs
    } catch {}
    return {
      summary: tidy(block(r, 'Summary')).slice(0, 700),
      question: tidy(block(r, 'Question')).slice(0, 500),
      nextStep: tidy(block(r, 'Next step')).slice(0, 300),
      resultStatus: block(r, 'Status').toLowerCase(),
      branch: block(r, 'Branch').replace(/\s*\(.*$/, ''),
      resultAt: at,
    }
  } catch {
    return {}
  }
}

async function buildBoard($: any): Promise<Board> {
  if (!(await locate($))) return { projects: [], queued: 0, today: 0, at: '', noHome: true }
  const reg: string = await $.fs.read(`${home}/registry.md`)
  let queueTxt = ''
  try {
    queueTxt = await $.fs.read(`${home}/queue.md`)
  } catch {}
  let ledger = ''
  try {
    ledger = await $.fs.read(`${home}/ledger.md`)
  } catch {}

  const rows: Proj[] = []
  for (const line of reg.split('\n')) {
    if (!line.startsWith('|')) continue
    const c = line.split('|').map(s => s.trim())
    const name = c[1] ?? ''
    if (!name || name === 'Project' || name.startsWith('---')) continue
    rows.push({
      name,
      path: c[2] ?? '',
      status: c[3] ?? '',
      session: c[4] ?? '',
      task: c[5] ?? '',
      taskId: c[7] ?? '',
      level: c[8] ?? '',
      summary: '',
      question: '',
      nextStep: '',
      resultStatus: '',
      resultAt: 0,
      branch: '',
    })
  }
  for (const p of rows) Object.assign(p, await readResult($, p.path, p.taskId))

  const queued = queueTxt.split('\n').filter(l => /^\|\s*20\d\d/.test(l)).length
  const today = new Date().toISOString().slice(0, 10)
  const todayCount = ledger
    .split('\n')
    .filter(l => l.includes(today) && /dispatched|reused|resumed/.test(l)).length
  let version = ''
  try {
    // the running plugin's own manifest, so the header says which version is loaded
    version = String(JSON.parse(await $.fs.read(`${$.plugin.root}/.claude-plugin/plugin.json`))?.version ?? '')
  } catch {}
  return { projects: rows, queued, today: todayCount, at: hhmm(new Date().toISOString()), version }
}

/** The ledger's newest rows and the whole queue, as cells. The files hold counts and times only. */
async function buildLists($: any): Promise<Lists> {
  const out: Lists = { ledger: [], queue: [] }
  if (!home) return out
  const dated = async (file: string): Promise<string[][]> => {
    try {
      return (await $.fs.read(`${home}/${file}`))
        .split('\n')
        .filter((l: string) => l.startsWith('|'))
        .map((l: string) => l.split('|').slice(1, -1).map((c: string) => c.trim()))
        .filter((c: string[]) => /^\d{4}-\d{2}-\d{2}$/.test(c[0] ?? ''))
    } catch {
      return []
    }
  }
  out.ledger = (await dated('ledger.md')).slice(-50).reverse()
  out.queue = await dated('queue.md')
  return out
}

async function findTranscript($: any, sessionId: string): Promise<string> {
  const hit = transcriptPath.get(sessionId)
  if (hit) return hit
  try {
    const config = (await $.env.get('CLAUDE_CONFIG_DIR')) || (userHome ? `${userHome}/.claude` : '')
    if (!config) return ''
    for (const dir of await $.fs.list(`${config}/projects`)) {
      const p = `${config}/projects/${dir.name}/${sessionId}.jsonl`
      if (dir.kind === 'dir' && (await $.fs.exists(p))) {
        transcriptPath.set(sessionId, p)
        return p
      }
    }
  } catch {}
  return ''
}

async function tailRows($: any, sessionId: string, max: number, want: number): Promise<Row[]> {
  const p = await findTranscript($, sessionId)
  if (!p) return []
  try {
    const { size, mtimeMs } = await $.fs.stat(p)
    writtenAt.set(sessionId, mtimeMs)
    const offset = Math.max(0, size - want)
    const txt: string = await $.fs.read(p, { offset, length: size - offset })
    const body = offset > 0 ? txt.slice(txt.indexOf('\n') + 1) : txt
    return parseRows(body, max)
  } catch {
    return []
  }
}

async function goalOf($: any, projPath: string, taskId: string): Promise<string> {
  const key = `${projPath}|${taskId}`
  const hit = goalCache.get(key)
  if (hit !== undefined) return hit
  let g = ''
  try {
    const b: string = await $.fs.read(`${projPath}/.git/unigent/tasks/${taskId}/brief.md`)
    g = block(b, 'Goal')
  } catch {}
  goalCache.set(key, g)
  return g
}

async function listAgents($: any, projects: Proj[]): Promise<LiveAgent[]> {
  const r = await $.process.run(['claude', 'agents', '--json'], { timeoutMs: 25000 })
  let items: any[] = []
  try {
    const d = JSON.parse(String(r.stdout ?? ''))
    items = Array.isArray(d) ? d : (d?.agents ?? d?.sessions ?? [])
  } catch {
    return []
  }
  const byName = new Map<string, LiveAgent>()
  for (const e of items) {
    if (mySessionId && e?.sessionId === mySessionId) {
      selfBackground = e.kind === 'background'
      continue
    }
    if (!e?.name) continue
    const m = NAME_RE.exec(String(e.name))
    if (!m) continue // not a unigent task session (the orchestrator itself, a manual one)
    const project = m[1] ?? ''
    const taskId = m[2] ?? ''
    const level = m[3] ?? ''
    const proj = projects.find(p => p.name === project)
    const shortId = String(e.id ?? String(e.sessionId).slice(0, 8))
    const goal = proj ? await goalOf($, proj.path, taskId) : ''
    const rows = await tailRows($, String(e.sessionId), 40, 120000)
    const res = [...rows].reverse().find(x => x.kind === 'text' && /^(#\s*Task result|Status:)/im.test(x.text.slice(0, 80)))
    // `claude agents` can keep saying working after a resumed turn has ended: when the
    // last thing written is the task result and the transcript has been quiet, it's idle.
    let state = String(e.state ?? '')
    const lastText = [...rows].reverse().find(x => x.kind === 'text' || x.kind === 'tool')
    const quiet = Date.now() - (writtenAt.get(String(e.sessionId)) ?? Date.now()) > QUIET_MS
    if (state === 'working' && quiet && lastText?.kind === 'text' && /^(#\s*Task result|Status:)/im.test(lastText.text.slice(0, 80)))
      state = 'blocked'
    const a: LiveAgent = {
      id: shortId,
      sessionId: String(e.sessionId),
      name: String(e.name),
      project,
      taskId,
      level,
      state,
      startedAt: Number(e.startedAt) || 0,
      goal,
      last: state === 'working' ? doingOf(rows) : activityOf(rows),
      isCurrent: !!proj && proj.session === shortId,
      regStatus: proj?.status ?? '',
      lastAt: writtenAt.get(String(e.sessionId)) ?? 0,
      resultStatus: res ? block(res.text, 'Status').toLowerCase() : '',
      resultSummary: res ? tidy(block(res.text, 'Summary')).slice(0, 700) : '',
      resultNext: res ? tidy(block(res.text, 'Next step')).slice(0, 300) : '',
      resultTs: res?.ts ?? '',
      turnAt: clockToday([...rows].reverse().find(x => x.kind === 'you')?.ts ?? ''),
    }
    const prev = byName.get(a.name)
    if (!prev || a.startedAt > prev.startedAt) byName.set(a.name, a)
  }
  return [...byName.values()].sort(
    (a, b) => (a.state === 'working' ? 0 : 1) - (b.state === 'working' ? 0 : 1) || b.startedAt - a.startedAt,
  )
}

// ---- one state per project ---------------------------------------------------------

type Kind = 'needs' | 'running' | 'review' | 'idle' | 'other'

function isWaiting(a: LiveAgent): boolean {
  return a.state !== 'working' && a.regStatus === 'needs-input'
}

function kindOf(p: Proj, ag: LiveAgent | undefined): Kind {
  if (ag?.state === 'working' || p.status === 'working') return 'running'
  if (p.status === 'needs-input' || p.status === 'failed' || (ag && isWaiting(ag))) return 'needs'
  if (p.status === 'dormant') return 'other'
  if (!p.summary && !ag) return 'other'
  if (p.resultStatus.startsWith('done') && p.resultAt && Date.now() - p.resultAt < REVIEW_WINDOW_MS)
    return 'review'
  return 'idle'
}

const LOOK: Record<Kind | 'stopped' | 'paused' | 'failed', { mark: string; color?: string }> = {
  needs: { mark: '▲', color: 'yellow' },
  running: { mark: '●', color: 'green' },
  review: { mark: '✓', color: 'cyan' },
  idle: { mark: '·' },
  other: { mark: '·', color: 'gray' },
  stopped: { mark: '■', color: 'gray' },
  paused: { mark: '‖', color: 'gray' },
  failed: { mark: '✕', color: 'red' },
}

function lookOf(p: Proj, k: Kind) {
  if (p.status === 'failed') return LOOK.failed
  if (k === 'idle' && (p.status === 'stopped' || p.status === 'paused')) return LOOK[p.status]
  return LOOK[k]
}

// ---- refreshing -----------------------------------------------------------------------

async function refreshBoard($: any) {
  try {
    const b = await buildBoard($)
    await update($, board, () => b)
  } catch {}
  try {
    const l = await buildLists($)
    await update($, lists, () => l)
  } catch {}
}

function refreshAgents($: any): Promise<void> {
  return (agentsRun ??= readAgents($).finally(() => {
    agentsRun = undefined
  }))
}

async function readAgents($: any) {
  try {
    const b = await read($, board)
    const list = await listAgents($, b.projects)
    for (const a of list) {
      known.set(a.name, a)
      const before = prevState.get(a.name)
      if (before === 'working' && a.state !== 'working') {
        const msg = isWaiting(a) ? `▲ ${a.project} is waiting for you` : `✓ ${a.project}'s agent finished its turn`
        $.ui.toast(msg)
        void Promise.resolve($.ui.notify(msg, { title: 'unigent', key: a.name, untilBack: true })).catch(() => {})
      }
      prevState.set(a.name, a.state)
    }
    await update($, agents, () => list)
    const w = list.filter(a => a.state === 'working').length
    const q = list.filter(isWaiting).length
    $.ui.status(w + q > 0 ? `● ${w} running${q ? ` · ▲ ${q} waiting for you` : ''}` : undefined)
  } catch {}
}

async function refreshStreams($: any) {
  if (busyStreams) return
  busyStreams = true
  try {
    const name = await read($, view)
    if (!name) return
    const list = await read($, agents)
    const a = list.find(x => x.name === name) ?? known.get(name)
    if (!a) return
    const rows = await tailRows($, a.sessionId, 120, 500000)
    await update($, streams, m => ({ ...m, [name]: rows }))
    // the terminal follows the end by itself while the reader is at the bottom; only the
    // first load of a chat jumps there, so reading back is never interrupted
    if (!lastSeen.has(name) && rows.length > 0) {
      lastSeen.set(name, 'opened')
      void Promise.resolve($.ui.scroll({ in: PANE, to: 'end' })).catch(() => {})
    }
  } catch {
  } finally {
    busyStreams = false
  }
}

/**
 * Hand this terminal to the agent's own session (`claude attach`): the owner talks to it
 * directly, with everything it shows. Leaving it (← then Esc) lands back in the orchestrator.
 */
async function attachAgent($: any, a: LiveAgent) {
  await update($, seen, m => ({ ...m, [a.project]: Date.now() }))
  if (selfBackground) {
    // this orchestrator is itself a background session shown in the agent view: there is
    // no terminal to hand over, but the agent view switches sessions natively
    await showSwitch($, a)
    return
  }
  // the dashboard is hidden while the agent has the window, so say how to come back first
  await update($, draft, d => ({ ...d, '#open': a.name }))
}

/** Hand the window to the agent (after the owner confirmed in the banner). */
async function openHere($: any, a: LiveAgent) {
  await update($, draft, d => ({ ...d, '#open': '' }))
  try {
    const r = await $.process.run(['claude', 'attach', a.id], { cwd: home || undefined, terminal: true })
    $.ui.toast(r.exitCode === 0 || r.exitCode === 130 ? '← back in unigent' : `← back in unigent (the agent view closed with ${r.exitCode})`)
  } catch (err: any) {
    const why = String(err?.message ?? err)
    if (/question|another program|turn/i.test(why)) {
      // no surface to copy to must not turn a refused attach into a thrown error
      await Promise.resolve($.ui.copy({ text: `claude attach ${a.id}` })).catch(() => {})
      $.ui.toast(`can't open it while Claude is busy here: try again when the reply ends (attach command copied)`)
    } else {
      await showSwitch($, a)
    }
  }
  void refreshAgents($)
  void refreshBoard($)
}

/** Show how to switch the main window to this agent through the agent view, and back. */
async function showSwitch($: any, a: LiveAgent) {
  await update($, draft, d => ({ ...d, '#switch': a.name }))
  void Promise.resolve($.ui.copy({ text: a.project })).catch(() => {})
  $.ui.toast(`← opens the agent list: pick ${a.project}'s agent · ← again and pick unigent to come back`)
}

async function openAgent($: any, a: LiveAgent) {
  known.set(a.name, a)
  lastSeen.delete(a.name)
  await update($, seen, m => ({ ...m, [a.project]: Date.now() }))
  await update($, view, () => a.name)
  await $.ui.open({ id: PANE, title: `unigent · ${a.project}`, focus: true })
  void refreshStreams($)
}

async function backToBoard($: any) {
  await update($, view, () => '')
  await $.ui.open({ id: PANE, title: 'unigent', focus: true })
}

// ---- talking to agents ------------------------------------------------------------------

type Delivery = { ok: boolean; how: string; why: string }

/** Answer a project's current session the unigent way (records, ledger, budget stay right). */
async function replyProject($: any, project: string, text: string, sessionId?: string): Promise<Delivery> {
  const why: string[] = []
  const deliver = async (to: any, msg: string): Promise<boolean> => {
    try {
      const r = await $.session.send({ to, text: msg })
      if (r?.isDelivered) return true
      why.push(String(r?.reason ?? 'not delivered'))
    } catch (err: any) {
      why.push(String(err?.message ?? err))
    }
    return false
  }
  try {
    const r = await unigent($, ['reply', project, text], 90000)
    if (r.exitCode === 0) return { ok: true, how: 'resumed', why: '' }
    if (r.exitCode === 3) {
      const live = parseLive(String(r.stdout ?? ''))
      const msg = live.message || `Reply from the owner (relayed by the orchestrator): ${text}`
      const ok =
        (live.to && (await deliver(live.to, msg))) || (sessionId ? await deliver({ sessionId }, msg) : false)
      if (ok) {
        await unigent($, ['reply', '--sent', project], 60000)
        return { ok: true, how: 'live', why: '' }
      }
    } else {
      why.push(clip(flat(String(r.stderr || r.stdout || `exit ${r.exitCode}`)), 160))
    }
  } catch (err: any) {
    why.push(String(err?.message ?? err))
  }
  return { ok: false, how: '', why: clip(why.join(' · '), 200) }
}

async function sendToAgent($: any, a: LiveAgent, text: string) {
  const t = text.trim()
  if (!t) return
  const stamp = Date.now()
  await update($, sent, m => ({
    ...m,
    [a.name]: [...(m[a.name] ?? []).filter(s => s.status !== 'failed'), { text: t, at: stamp, status: 'sending' as const }],
  }))

  let res: Delivery = { ok: false, how: '', why: '' }
  if (a.isCurrent) res = await replyProject($, a.project, t, a.sessionId)
  if (!res.ok) {
    // an older parked session, or unigent could not reach it: message it directly
    try {
      const r = await $.session.send({
        to: { sessionId: a.sessionId },
        text: `Message from the owner (typed in the unigent panel): ${t}`,
      })
      if (r?.isDelivered) res = { ok: true, how: 'direct', why: '' }
      else res.why = [res.why, String(r?.reason ?? 'not delivered')].filter(Boolean).join(' · ')
    } catch (err: any) {
      res.why = [res.why, String(err?.message ?? err)].filter(Boolean).join(' · ')
    }
  }

  await update($, sent, m => ({
    ...m,
    [a.name]: (m[a.name] ?? []).map(s =>
      s.at === stamp ? { ...s, status: res.ok ? ('delivered' as const) : ('failed' as const), note: res.ok ? res.how : res.why } : s,
    ),
  }))
  if (res.ok) await update($, draft, d => ({ ...d, [a.name]: '' }))
  else $.ui.toast(`✕ not sent to ${a.project}: ${friendly(res.why)}`)
  void refreshStreams($)
}

async function answerProject($: any, p: Proj, text: string, ag?: LiveAgent) {
  const t = text.trim()
  if (!t) return
  $.ui.toast(`sending to ${p.name}…`)
  const res = await replyProject($, p.name, t, ag?.sessionId)
  if (res.ok) {
    await update($, draft, d => ({ ...d, [`answer:${p.name}`]: '' }))
    $.ui.toast(`✓ answered ${p.name} (${res.how})`)
    await refreshBoard($)
    void refreshAgents($)
  } else {
    $.ui.toast(`✕ not sent to ${p.name}: ${friendly(res.why)}`)
  }
}

async function pauseProject($: any, project: string) {
  try {
    const r = await unigent($, ['pause', project], 60000)
    $.ui.toast(r.exitCode === 0 ? `‖ ${project} paused (resume within the hour)` : `couldn't pause ${project}: ${friendly(flat(String(r.stderr || r.stdout)))}`)
  } catch (err: any) {
    $.ui.toast(`couldn't pause ${project}: ${friendly(String(err?.message ?? err))}`)
  }
  await refreshBoard($)
  void refreshAgents($)
}

// ---- layout helpers ---------------------------------------------------------------------

/** Pad or clip to exactly n columns. */
function fit(s: string, n: number): string {
  if (n <= 0) return ''
  const c = [...s]
  if (c.length > n) s = clip(s, n)
  return s + ' '.repeat(Math.max(0, n - [...s].length))
}

function fitLeft(s: string, n: number): string {
  const c = [...s]
  return c.length >= n ? s : ' '.repeat(n - c.length) + s
}

/** Markdown tables become one line: "table · N rows". */
function dropTables(s: string): string {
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
function prose(s: string): string {
  return basenames(flat(dropTables(s))).replace(/\s*\[(?:\s*--?[\w=-]+\s*)+\]/g, '')
}

/** Keep the fold flags (#idle, pause?:x, q:x …), set at most one expanded row. */
function onlyRow(list: string[], name: string): string[] {
  const keep = list.filter(k => k.startsWith('#') || k.includes(':'))
  return list.includes(name) ? keep : [...keep, name]
}

/** Before the agent takes the window: how to come back, and the button that opens it. */
function openBanner($: any, e: any, drafts: Record<string, string>, live: LiveAgent[]) {
  const name = drafts['#open'] ?? ''
  if (!name) return null
  const { Box, Text, Button } = $.ui.resolve(e)
  const a = live.find(x => x.name === name) ?? known.get(name)
  if (!a) return null
  return (
    <Box key="open-banner" flexDirection="column" marginBottom={1}>
      <Text bold>Open {a.project}'s chat in this window?</Text>
      <Text dimColor wrap="wrap">
        Back to unigent: ← then Esc. Don't pick “unigent” in that list.
      </Text>
      <Box gap={2}>
        <Button key="open-now" variant="primary" autoFocus onPress={() => {
            void openHere($, a)
          }}>
          Open
        </Button>
        <Button key="open-cancel" plain onPress={() => update($, draft, d => ({ ...d, '#open': '' }))}>
          <Text dimColor>cancel</Text>
        </Button>
      </Box>
    </Box>
  )
}

/** While this orchestrator runs in the background: how to switch the main window. */
function switchBanner($: any, e: any, drafts: Record<string, string>, live: LiveAgent[]) {
  const name = drafts['#switch'] ?? ''
  if (!name) return null
  const { Box, Text, Button } = $.ui.resolve(e)
  const a = live.find(x => x.name === name) ?? known.get(name)
  if (!a) return null
  return (
    <Box key="switch-banner" flexDirection="column" marginBottom={1}>
      <Text bold>Switch the main window to {a.project}</Text>
      <Text dimColor wrap="wrap">
        Press ← in the chat, pick {a.project} (name copied). ← again and pick unigent to return.
      </Text>
      <Button key="switch-ok" plain onPress={() => update($, draft, d => ({ ...d, '#switch': '' }))}>
        <Text dimColor>got it</Text>
      </Button>
    </Box>
  )
}

// ---- the board ---------------------------------------------------------------------------

async function renderBoard($: any, e: any) {
  const { Box, Text, Button, Input, Markdown } = $.ui.resolve(e)
  // one cell of padding on each side: everything below lays out in the inner width
  const cols: number = Math.max(30, (e.props?.bodyColumns ?? 70) - 2)
  const narrow = cols < 60
  const b = await read($, board)
  const open = await read($, expanded)
  const live = await read($, agents)
  const drafts = await read($, draft)
  const seenAt = await read($, seen)
  const lst = await read($, lists)
  const curTab = (await read($, tab)) || 'projects'
  if (b.noHome) return <Text wrap="wrap">{NO_HOME}</Text>
  const isOpen = (n: string) => open.includes(n)
  const agentsOf = (project: string) => live.filter(a => a.project === project)
  const mainAgent = (project: string) => {
    const list = agentsOf(project)
    return list.find(a => a.state === 'working') ?? list.find(a => a.isCurrent) ?? list[0]
  }
  const flag = async (key: string) => {
    await update($, expanded, list => (list.includes(key) ? list.filter(x => x !== key) : [...list, key]))
  }
  const expand = async (name: string) => {
    await update($, expanded, list => onlyRow(list, name))
  }
  const copy = async (text: string, press: any) => {
    await $.ui.copy({ text, surface: press?.surface })
    $.ui.toast('copied')
  }
  const runRefresh = async () => {
    await refreshBoard($)
    await refreshAgents($)
  }
  const runCleanup = async () => {
    $.ui.toast('cleanup running…')
    try {
      const r = await unigent($, ['cleanup'], 120000)
      const removed = (String(r.stdout ?? '').match(/removed|deleted/gi) ?? []).length
      $.ui.toast(`cleanup done (${removed} removed)`)
      await refreshBoard($)
    } catch {
      $.ui.toast('cleanup failed: run `unigent cleanup` in a terminal')
    }
  }

  // a follow-up turn answers in the transcript without rewriting result.md: prefer the newer one
  const real = b.projects
    .filter(p => p.path)
    .map(p => {
      const ag = mainAgent(p.name)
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
  for (const p of real) groups[kindOf(p, mainAgent(p.name))].push(p)
  groups.review.sort((x, y) => y.resultAt - x.resultAt)
  const recent = (p: Proj) => p.resultAt || taskStart(p.taskId)
  groups.idle.sort((x, y) => recent(y) - recent(x))
  groups.other.sort((x, y) => recent(y) - recent(x))
  const rest = [...groups.idle, ...groups.other]

  // columns: glyph 2 · name · activity · age (right)
  const AGE = narrow ? 4 : 5
  const NAME = narrow ? cols - 2 - AGE - 1 : 20
  const ACT = narrow ? 0 : cols - 2 - NAME - AGE - 1
  const body = cols - 2

  const verbs = (p: Proj, ag: LiveAgent | undefined, k: Kind) => {
    const asking = isOpen(`pause?:${p.name}`)
    return (
      <Box key={`v-${p.name}`} gap={3}>
        {ag && (
          <Button key={`chat-${p.name}`} plain hotkey="o" onPress={() => {
              void attachAgent($, ag)
            }}>
            <Text color="cyan">chat</Text>
          </Button>
        )}
        {ag && (
          <Button key={`peek-${p.name}`} plain hotkey="p" onPress={() => openAgent($, ag)}>
            <Text color="cyan">peek</Text>
          </Button>
        )}
        {k === 'running' && (
          <Button
            key={`pause-${p.name}`}
            plain
            onPress={async () => {
              await flag(`pause?:${p.name}`)
              if (asking) void pauseProject($, p.name)
            }}
          >
            <Text color={asking ? 'yellow' : undefined} dimColor={!asking}>
              {asking ? 'pause now?' : 'pause'}
            </Text>
          </Button>
        )}
      </Box>
    )
  }

  // one line per project; a second block only when expanded
  const row = (p: Proj, k: Kind) => {
    const ag = mainAgent(p.name)
    const more = ''
    const unread = k === 'review' && p.resultAt > (seenAt[p.name] ?? 0)
    const budget = BUDGET_MIN[p.level] ?? 0
    const turnAt = ag?.turnAt || ag?.startedAt || taskStart(p.taskId)
    const when =
      k === 'running' ? age(turnAt) : k === 'review' ? age(p.resultAt) : age(p.resultAt || taskStart(p.taskId))
    const doing = ag?.state === 'working' ? activityWords(ag.last) : ''
    const act =
      k === 'running'
        ? doing && !/^(done|needs input|failed)\b/i.test(doing)
          ? doing
          : 'working'
        : k === 'review'
          ? firstSentence(prose(p.nextStep)) || firstSentence(prose(p.summary || p.task))
          : ''
    const quiet = k === 'idle' || k === 'other'
    const glyph = k === 'running' ? '●' : k === 'review' ? '✓' : p.status === 'paused' ? '‖' : '·'
    const exp = isOpen(p.name)
    return (
      <Box key={`p-${p.name}`} flexDirection="column">
        <Box>
          <Text color={k === 'running' ? 'green' : undefined} dimColor={quiet}>
            {glyph}{' '}
          </Text>
          <Button key={`row-${p.name}`} plain onPress={() => expand(p.name)}>
            <Text bold={unread} dimColor={quiet} color={exp ? 'cyan' : undefined}>
              {fit(p.name + more, NAME).trimEnd()}
            </Text>
          </Button>
          <Text>{' '.repeat(Math.max(0, NAME - [...fit(p.name + more, NAME).trimEnd()].length))}</Text>
          {ACT > 0 && <Text dimColor>{fit(act && !exp ? ' ' + act : '', ACT)}</Text>}
          <Text dimColor>
            {fitLeft(' ' + when, AGE + 1)}
          </Text>
        </Box>
        {exp && (
          <Box flexDirection="column" marginLeft={2}>
            {narrow && act !== '' && <Text wrap="wrap">{act}</Text>}
            {k === 'running' && budget > 0 && (
              <Text dimColor>
                turn {age(turnAt)} of {budget}m · {p.level}
              </Text>
            )}
            {k !== 'running' && p.summary !== '' && (
              <Text wrap="wrap">{clip(prose(p.summary), body * 3)}</Text>
            )}
            {k !== 'running' && p.summary === '' && <Text dimColor>no result yet</Text>}
            {k !== 'running' && p.nextStep !== '' && (
              <Text wrap="wrap" dimColor>
                {clip(`Next: ${prose(p.nextStep)}`, body * 2)}
              </Text>
            )}
            {!narrow && k !== 'running' && p.branch !== '' && p.branch !== '-' && (
              <Text dimColor>{clip(p.branch, body)}</Text>
            )}
            {verbs(p, ag, k)}
          </Box>
        )}
      </Box>
    )
  }

  // a project that needs the owner: question, options, answer field
  const needsItem = (p: Proj) => {
    const ag = mainAgent(p.name)
    const q = p.question || (p.status === 'failed' ? `failed: ${firstSentence(p.summary || p.task)}` : p.summary)
    const opts = optionsOf(q)
    const asksApproval = /unigent approve|signed approval/i.test(q)
    const dkey = `answer:${p.name}`
    const qKey = `q:${p.name}`
    const cut = cutMd(basenames(dropTables(q)), body * (narrow ? 5 : 4))
    const t = p.resultAt || taskStart(p.taskId)
    const exp = isOpen(p.name)
    return (
      <Box key={`n-${p.name}`} flexDirection="column" marginBottom={1}>
        <Box>
          <Text color="yellow">▲ </Text>
          <Button key={`nrow-${p.name}`} plain onPress={() => expand(p.name)}>
            <Text color="yellow" bold>
              {fit(p.name, cols - 2 - 6).trimEnd()}
            </Text>
          </Button>
          <Text>{' '.repeat(Math.max(0, cols - 2 - 6 - [...fit(p.name, cols - 2 - 6).trimEnd()].length))}</Text>
          <Text dimColor>{fitLeft(age(t), 6)}</Text>
        </Box>
        <Box flexDirection="column" marginLeft={2}>
          {q !== '' && <Markdown text={isOpen(qKey) ? basenames(q) : cut.text} />}
          {cut.more && (
            <Button key={`qm-${p.name}`} plain onPress={() => flag(qKey)}>
              <Text dimColor>{isOpen(qKey) ? 'less' : 'more ▸'}</Text>
            </Button>
          )}
          {opts.map(o => (
            <Box key={`opt-${p.name}-${o.letter}`}>
              <Button
                key={`optb-${p.name}-${o.letter}`}
                plain
                onPress={async () => {
                  await update($, draft, d => ({ ...d, [dkey]: o.letter }))
                  void Promise.resolve($.ui.focus({ requestId: PANE, key: `ans-${p.name}` })).catch(() => {})
                }}
              >
                <Text color="cyan" bold>
                  {o.letter}
                </Text>
              </Button>
              <Box width={body - 3}>
                <Text wrap="wrap">{'  ' + (o.label || o.letter)}</Text>
              </Box>
            </Box>
          ))}
          <Input
            key={`ans-${p.name}`}
            placeholder={opts.length ? '› pick a letter or type an answer…' : '› answer…'}
            value={drafts[dkey] ?? ''}
            onInput={(v: string) => {
              void update($, draft, d => ({ ...d, [dkey]: v }))
            }}
            onSubmit={(v: string) => {
              void answerProject($, p, v, ag)
            }}
          />
          {asksApproval && (
            <Button key={`approve-${p.name}`} plain onPress={(press: any) => copy(`unigent approve ${p.name} "what you approve"`, press)}>
              <Text dimColor>needs your signed approval · copy command</Text>
            </Button>
          )}
          {exp && verbs(p, ag, 'needs')}
        </Box>
      </Box>
    )
  }

  const active = groups.running.length + groups.review.length
  const ver = b.version ? `  v${b.version}` : ''
  const needsTxt = groups.needs.length > 0 ? `  ▲ ${groups.needs.length}` : ''
  const showRest = isOpen('#idle')

  // the other views: a capped list each, so the tab row below always stays in view
  const LIST_MAX = 12
  const room = (indent: number) => Math.max(10, cols - indent)
  const listRows = (items: string[], empty: string) =>
    items.length === 0 ? (
      <Box marginLeft={2}>
        <Text dimColor>{empty}</Text>
      </Box>
    ) : (
      <Box flexDirection="column" marginLeft={2}>
        {items.slice(0, LIST_MAX).map((t, i) => (
          <Text key={`l-${i}`} wrap="truncate-end">
            {clip(t, room(2))}
          </Text>
        ))}
        {items.length > LIST_MAX && <Text dimColor>+{items.length - LIST_MAX} more</Text>}
      </Box>
    )
  const otherView = (() => {
    switch (curTab) {
      case 'agents':
        return listRows(
          live.map(a => `${a.name}  ${a.level}  ${a.state === 'working' ? 'running' : a.state}  ${age(a.startedAt)}`),
          'No task sessions running',
        )
      case 'registry':
        return listRows(
          b.projects.map(p => `${p.name}  ${p.status || '-'}  ${p.level || '-'}  ${p.task || ''}`),
          'No projects registered',
        )
      case 'ledger':
        return listRows(
          lst.ledger.map(c => `${c[0] ?? ''} ${c[1] ?? ''}  ${c[3] ?? ''}  ${c[6] ?? ''}  ${c[7] ?? ''}`),
          'The ledger has no entries yet',
        )
      case 'queue':
        return listRows(
          lst.queue.map(c => `${c[0] ?? ''}  ${c[1] ?? ''}  ${c[2] ?? ''}  ${c[3] ?? ''}  ${c[4] ?? ''}`),
          'No queued work',
        )
      case 'questions':
        return listRows(
          groups.needs.map(p => `▲ ${p.name}: ${firstSentence(p.question || p.summary || p.task)}`),
          'No questions waiting for you',
        )
      default:
        return null
    }
  })()
  // one key per view; the active view is in brackets and cyan
  const TABS = [
    { k: 'projects', long: 'Projects', short: 'Proj', key: 'p' },
    { k: 'agents', long: 'Agents', short: 'Agents', key: 'a' },
    { k: 'registry', long: 'Registry', short: 'Reg', key: 'g' },
    { k: 'ledger', long: 'Ledger', short: 'Ledger', key: 'l' },
    { k: 'queue', long: 'Queue', short: 'Queue', key: 'u' },
    { k: 'questions', long: 'Questions', short: 'Qs', key: 'q' },
  ]
  const tabRow = (
    <Box gap={1} marginTop={1}>
      {TABS.map(t => {
        const on = t.k === curTab
        const label = narrow ? t.short : t.long
        return (
          <Button key={`tab-${t.k}`} plain hotkey={t.key} onPress={() => update($, tab, () => t.k)}>
            <Text color={on ? 'cyan' : undefined} bold={on} dimColor={!on}>
              {on ? `[${label}]` : label}
            </Text>
          </Button>
        )
      })}
    </Box>
  )

  return (
    <Box flexDirection="column">
      <Box flexDirection="column" marginLeft={1} marginTop={1} marginBottom={1}>
      {openBanner($, e, drafts, live)}
      {switchBanner($, e, drafts, live)}
      <Box flexDirection="column" marginBottom={1}>
        <Box>
          <Text bold color="cyan">
            {BANNER[0]}
          </Text>
          <Text>{' '.repeat(Math.max(1, cols - BANNER_W - b.at.length))}</Text>
          <Button key="refresh" plain onPress={() => {
              void runRefresh()
            }}>
            <Text dimColor>{b.at}</Text>
          </Button>
        </Box>
        <Box>
          <Text bold color="cyan">
            {BANNER[1]}
          </Text>
          <Text dimColor>{ver}</Text>
          <Text color="yellow">{needsTxt}</Text>
        </Box>
      </Box>

      {curTab === 'projects' && groups.needs.map(needsItem)}
      {curTab === 'projects' && groups.running.map(p => row(p, 'running'))}
      {curTab === 'projects' && groups.review.map(p => row(p, 'review'))}
      {curTab === 'projects' && groups.needs.length + active === 0 && <Text dimColor>nothing needs you</Text>}

      {curTab === 'projects' && rest.length > 0 && (
        <Box flexDirection="column" marginTop={1}>
          <Button key="fold-idle" plain onPress={() => flag('#idle')}>
            <Text dimColor>
              {'  '}
              {rest.length} idle {showRest ? '▾' : '▸'}
            </Text>
          </Button>
          {showRest && groups.idle.map(p => row(p, 'idle'))}
          {showRest && groups.other.map(p => row(p, 'other'))}
          {showRest && (
            <Box marginTop={1} gap={1}>
              <Text dimColor>
                {'  '}
                {b.today} task{b.today === 1 ? '' : 's'} today{b.queued ? ` · ${b.queued} queued` : ''} ·
              </Text>
              <Button key="cleanup" plain onPress={() => {
                  void runCleanup()
                }}>
                <Text dimColor underline>
                  cleanup
                </Text>
              </Button>
            </Box>
          )}
        </Box>
      )}
      {curTab !== 'projects' && <Box flexDirection="column" marginTop={1}>{otherView}</Box>}
      {tabRow}
      </Box>
    </Box>
  )
}

// ---- one agent, peeked ---------------------------------------------------------------

type Block =
  | { t: 'you'; ts: string; text: string }
  | { t: 'agent'; ts: string; text: string }
  | { t: 'result'; ts: string; text: string }
  | { t: 'tools'; ts: string; rows: Row[] }

function toBlocks(rows: Row[]): Block[] {
  const out: Block[] = []
  for (const r of rows) {
    if (r.kind === 'you') {
      const text = stripRelay(r.text)
      if (text) out.push({ t: 'you', ts: r.ts, text })
    } else if (r.kind === 'text') {
      const isResult = /^(#\s*Task result|Status:)/im.test(r.text.slice(0, 80))
      out.push({ t: isResult ? 'result' : 'agent', ts: r.ts, text: r.text })
    } else {
      const prev = out.at(-1)
      if (prev?.t === 'tools') prev.rows.push(r)
      else out.push({ t: 'tools', ts: r.ts, rows: [r] })
    }
  }
  return out
}

/** The dispatch prompt unigent sends first: long, and about the brief. */
function isBrief(text: string): boolean {
  return text.length > 400 || /^(#\s*)?(Task|Brief)\b|brief\.md|You are a unigent task session/i.test(text.slice(0, 200))
}

async function renderAgent($: any, e: any, name: string) {
  const { Box, Text, Button, Input, Markdown, Progress } = $.ui.resolve(e)
  const cols: number = Math.max(30, e.props?.bodyColumns ?? 70)
  const narrow = cols < 60
  const list = await read($, agents)
  const all = await read($, streams)
  const outbox = await read($, sent)
  const open = await read($, expanded)
  const drafts = await read($, draft)
  const a = list.find(x => x.name === name) ?? known.get(name)
  const rows = all[name] ?? []

  if (!a) {
    return (
      <Box flexDirection="column">
        <Button key="back-missing" plain hotkey="b" onPress={() => backToBoard($)}>
          <Text color="cyan">← board</Text>
        </Button>
        <Text dimColor>This agent's session has ended.</Text>
      </Box>
    )
  }

  const isOpen = (k: string) => open.includes(k)
  const toggle = async (k: string) => {
    await update($, expanded, l => (l.includes(k) ? l.filter(x => x !== k) : [...l, k]))
  }
  const copy = async (text: string, press: any) => {
    await $.ui.copy({ text, surface: press?.surface })
    $.ui.toast('copied')
  }

  const bd = await read($, board)
  const proj = bd.projects.find(p => p.name === a.project)
  const k: Kind = proj ? kindOf(proj, a) : a.state === 'working' ? 'running' : isWaiting(a) ? 'needs' : 'idle'
  const working = k === 'running'
  const waiting = k === 'needs'
  const stateWord = working ? 'running' : waiting ? 'waiting' : k === 'review' ? 'done' : 'idle'
  const stateAge = working ? age(a.turnAt || a.startedAt) : age(a.lastAt)

  const TAG = 5
  const W = cols - TAG
  const blocks = toBlocks(rows)
  const lastResultIdx = blocks.map(x => x.t).lastIndexOf('result')
  const SHOW = 10
  const histKey = `hist:${name}`
  const from = isOpen(histKey) ? Math.max(0, blocks.length - 60) : Math.max(0, blocks.length - SHOW)
  const earlier = from

  const youRows = rows.filter(r => r.kind === 'you')
  const inTranscript = (t: string) => youRows.some(r => stripRelay(r.text).includes(t))
  const mine = (outbox[name] ?? []).filter(s => !inTranscript(s.text))
  const failed = mine.filter(s => s.status === 'failed').at(-1)
  const pendingSend = mine.filter(s => s.status !== 'failed').at(-1)

  // one event: a 5-column tag, then its text
  const line = (key: string, tag: string, text: any, opts: { color?: string; dim?: boolean; ts?: string; onPress?: () => any } = {}) => {
    const ts = !narrow && opts.ts ? opts.ts : ''
    const words = typeof text === 'string' ? fit(text, W - (ts ? ts.length + 1 : 0)) + (ts ? ' ' + ts : '') : text
    const content = (
      <Text color={opts.color} dimColor={opts.dim} wrap="truncate-end">
        {words}
      </Text>
    )
    return (
      <Box key={key}>
        <Text color={opts.color} dimColor={opts.dim ?? !opts.color}>
          {fit(tag, TAG)}
        </Text>
        {opts.onPress ? (
          <Button key={`${key}-b`} plain onPress={opts.onPress}>
            {content}
          </Button>
        ) : (
          content
        )}
      </Box>
    )
  }

  const fold = (key: string, tag: string, text: string, opts: { ts?: string; dim?: boolean; md?: boolean } = {}) => {
    const one = opts.md ? firstSentence(prose(text)) : flat(text)
    const long = [...flat(text)].length > [...one].length + 2 || [...one].length > W - (opts.ts ? opts.ts.length + 1 : 0)
    if (!long) return line(key, tag, one, { ts: opts.ts, dim: opts.dim })
    if (!isOpen(key))
      return line(key, tag, clip(one, W - 2 - (opts.ts ? opts.ts.length + 1 : 0)) + ' ▸', { ts: opts.ts, dim: opts.dim, onPress: () => toggle(key) })
    return (
      <Box key={key} flexDirection="column">
        {line(`${key}-h`, tag, '▾ less', { dim: true, ts: opts.ts, onPress: () => toggle(key) })}
        <Box marginLeft={TAG} width={W}>
          {opts.md ? <Markdown text={clip(basenames(text), 3000)} /> : <Text wrap="wrap">{text}</Text>}
        </Box>
      </Box>
    )
  }

  const draw = (bk: Block, li: number) => {
    const i = li + from
    if (bk.t === 'you') {
      if (isBrief(bk.text)) {
        const key = `brief:${name}:${i}`
        return (
          <Box key={`b-${i}`} flexDirection="column">
            {line(`y-${i}`, 'you', isOpen(key) ? 'task brief ▾' : 'task brief ▸', { dim: true, ts: bk.ts, onPress: () => toggle(key) })}
            {isOpen(key) && (
              <Box marginLeft={TAG}>
                <Text dimColor wrap="wrap">
                  {clip(prose(a.goal || bk.text), W * 4)}
                </Text>
              </Box>
            )}
          </Box>
        )
      }
      return fold(`you:${name}:${i}`, 'you', bk.text, { ts: bk.ts })
    }
    if (bk.t === 'agent') {
      const key = `say:${name}:${i}`
      const nx = blocks[i + 1]
      const tl = nx && nx.t === 'tools' && !nx.rows.some(r => r.isError) ? nx.rows.filter(r => r.kind === 'tool').length : 0
      const tail = tl ? ` · ${tl} tool${tl === 1 ? '' : 's'}` : ''
      return (
        <Box key={`b-${i}`} flexDirection="column">
          {isOpen(key) ? (
            <Box flexDirection="column">
              {line(`a-${i}-h`, '·', `▾ less${tail}`, { dim: true, ts: bk.ts, onPress: () => toggle(key) })}
              <Box marginLeft={TAG} width={W}>
                <Markdown text={clip(basenames(bk.text), 3000)} />
              </Box>
            </Box>
          ) : (
            line(
              `a-${i}`,
              '·',
              (() => {
                const one = firstSentence(prose(bk.text))
                const more = [...prose(bk.text)].length > [...one].length + 2
                return clip(one, W - tail.length - (more ? 4 : 2)) + (more ? ' ▸' : '') + tail
              })(),
              { onPress: () => toggle(key) },
            )
          )}
        </Box>
      )
    }
    if (bk.t === 'result') {
      const st = block(bk.text, 'Status') || 'result'
      const ok = /done/i.test(st)
      const sum = prose(block(bk.text, 'Summary') || bk.text)
      const next = prose(block(bk.text, 'Next step'))
      const key = `res:${name}:${i}`
      if (i !== lastResultIdx) return fold(`old:${name}:${i}`, ok ? '✓' : '▲', block(bk.text, 'Summary') || bk.text, { dim: true, ts: bk.ts, md: true })
      const full = isOpen(key)
      const cap = W * 3
      return (
        <Box key={`b-${i}`} flexDirection="column">
          <Box>
            <Text color={ok ? undefined : 'yellow'}>{fit(ok ? '✓' : '▲', TAG)}</Text>
            <Box width={W} flexDirection="column">
              <Text wrap="wrap">{full ? sum : clip(sum, cap)}</Text>
              {sum.length > cap && (
                <Button key={`rm-${i}`} plain onPress={() => toggle(key)}>
                  <Text dimColor>{full ? 'less' : 'more ▸'}</Text>
                </Button>
              )}
            </Box>
          </Box>
          {next !== '' && (
            <Box>
              <Text dimColor>{fit('→', TAG)}</Text>
              <Box width={W}>
                <Text wrap="wrap">{clip(next, W * 2)}</Text>
              </Box>
            </Box>
          )}
        </Box>
      )
    }
    // a run of tool calls: one line, unless it rides on the message before it
    const pv = blocks[i - 1]
    if (pv?.t === 'agent' && !bk.rows.some(r => r.isError) && li > 0) return null
    const calls = bk.rows.filter(r => r.kind === 'tool')
    const errs = bk.rows.filter(r => r.kind === 'result' && r.isError).length
    const key = `tools:${name}:${i}`
    const label = errs
      ? `${calls.length} tool${calls.length === 1 ? '' : 's'} · ${errs} failed`
      : calls.length === 1
        ? activityWords(calls[0]!.text)
        : `${calls.length} tools`
    return (
      <Box key={`b-${i}`} flexDirection="column">
        {line(`t-${i}`, '·', `${label}${calls.length > 1 || errs ? (isOpen(key) ? ' ▾' : ' ▸') : ''}`, {
          dim: true,
          onPress: calls.length > 1 || errs ? () => toggle(key) : undefined,
        })}
        {isOpen(key) &&
          bk.rows
            .filter(r => r.kind === 'tool' || r.isError)
            .slice(-12)
            .map((r, j) => (
              <Box key={`tr-${i}-${j}`} marginLeft={TAG}>
                <Text dimColor={!r.isError} color={r.isError ? 'red' : undefined} wrap="truncate-end">
                  {clip(r.kind === 'tool' ? activityWords(r.text) : `✕ ${r.text}`, W)}
                </Text>
              </Box>
            ))}
      </Box>
    )
  }

  const pauseAsk = isOpen(`pause?:${a.project}`)

  return (
    <Box flexDirection="column">
      {openBanner($, e, drafts, list)}
      {switchBanner($, e, drafts, list)}
      <Box>
        <Button key="back" plain hotkey="b" onPress={() => backToBoard($)}>
          <Text bold>{fit(`← ${a.project}`, cols - (narrow ? 12 : 18))}</Text>
        </Button>
        <Text color={working ? 'green' : waiting ? 'yellow' : undefined} dimColor={!working && !waiting}>
          {fitLeft(`${stateWord} ${stateAge}`, narrow ? 12 : 18)}
        </Text>
      </Box>
      {!narrow && a.goal !== '' && (
        <Text dimColor wrap="truncate-end">
          {'  ' + clip(prose(a.goal), cols - 2)}
        </Text>
      )}
      <Box flexDirection="column" marginTop={1}>
        {rows.length === 0 && <Text dimColor>loading…</Text>}
        {earlier > 0 && line('hist', '', `▴ ${earlier} earlier`, { dim: true, onPress: () => toggle(histKey) })}
        {isOpen(histKey) && line('hist-hide', '', '▾ hide earlier', { dim: true, onPress: () => toggle(histKey) })}
        {blocks.slice(from).map(draw)}
        {pendingSend &&
          line('sent', 'you', flat(pendingSend.text), {
            dim: true,
            ts: pendingSend.status === 'sending' ? '…' : hhmm(new Date(pendingSend.at).toISOString()),
          })}
        {failed && (
          <Box flexDirection="column">
            <Box>
              <Text color="red">{fit('✕', TAG)}</Text>
              <Button key="err-details" plain onPress={() => toggle(`err:${name}`)}>
                <Text color="red" wrap="truncate-end">
                  {clip(friendly(failed.note ?? '').replace(/^not sent: /, 'not sent: '), W - 8)}
                </Text>
              </Button>
              <Text>{'   '}</Text>
              <Button key="retry" plain onPress={() => {
                  void sendToAgent($, a, failed.text)
                }}>
                <Text color="cyan">
                  retry
                </Text>
              </Button>
            </Box>
            {isOpen(`err:${name}`) && (
              <Box marginLeft={TAG} flexDirection="column">
                <Text dimColor wrap="wrap">
                  {failed.note}
                </Text>
                <Button key="copy-failed" plain onPress={(press: any) => copy(failed.text, press)}>
                  <Text dimColor underline>
                    copy message
                  </Text>
                </Button>
              </Box>
            )}
          </Box>
        )}
        {working && <Progress label={clip(activityWords(a.last) || 'working', cols - 4)} />}
        {waiting && line('ask', '▲', 'it asked you something · answer below', { color: 'yellow' })}
      </Box>
      <Box marginTop={1} flexDirection="column" borderStyle="round" borderColor="gray" paddingX={1}>
        <Input
          key={`msg-${a.id}`}
          placeholder={`› message ${a.project}…`}
          value={drafts[name] ?? ''}
          onInput={(v: string) => {
            void update($, draft, d => ({ ...d, [name]: v }))
          }}
          onSubmit={(v: string) => {
            void sendToAgent($, a, v)
          }}
        />
        <Box gap={2}>
          <Button key="attach-main" plain hotkey="o" onPress={() => {
              void attachAgent($, a)
            }}>
            <Text color="cyan">chat</Text>
          </Button>
          {working && (
            <Button
              key="pause-chat"
              plain
              onPress={async () => {
                await toggle(`pause?:${a.project}`)
                if (pauseAsk) void pauseProject($, a.project)
              }}
            >
              <Text color={pauseAsk ? 'yellow' : undefined} dimColor={!pauseAsk}>
                {pauseAsk ? 'pause now?' : 'pause'}
              </Text>
            </Button>
          )}
          {!narrow && <Text dimColor>(opens it here · come back with ← then Esc)</Text>}
        </Box>
      </Box>
    </Box>
  )
}

// ---- the mod ---------------------------------------------------------------------------------

/** Whether this session runs in the unigent home: the orchestrator. */
async function isOrchestrator($: any): Promise<boolean> {
  if (!(await locate($))) return false
  try {
    const real = async (p: string) => (await $.fs.stat(p, { resolve: true })).realPath ?? p
    return (await real(await $.session.cwd())) === (await real(home))
  } catch {
    return false
  }
}

export const register: Register = on => {
  on('session.start', async ($, e, next) => {
    try {
      mySessionId = await $.session.id()
    } catch {}
    await $.command.register({ name: 'unigent', description: 'Open the live unigent control board' })
    await $.command.register({
      name: 'agent',
      description: "Open a project's live agent and chat with it: /agent <project>",
    })
    // every session loads the plugin: the orchestrator opens the board at once, any other session
    // only offers /unigent and /agent and starts polling when the owner opens it there
    if (await isOrchestrator($)) {
      await startPolling($)
      void $.ui.open({ id: PANE, title: 'unigent' })
    }
    return next(e)
  })

  on('command.run', { command: 'unigent' }, async $ => {
    await startPolling($)
    await update($, view, () => '')
    await refreshBoard($)
    void refreshAgents($)
    await $.ui.open({ id: PANE, title: 'unigent', focus: true })
    return { text: home ? 'unigent board opened.' : NO_HOME }
  })

  on('command.run', { command: 'agent' }, async ($, e) => {
    const arg = String((e as any).args ?? '').trim()
    if (!(await locate($))) return { text: NO_HOME }
    await startPolling($)
    await refreshBoard($)
    await refreshAgents($)
    const list = await read($, agents)
    const a =
      (arg ? (list.find(x => x.project === arg) ?? list.find(x => x.name.includes(arg))) : undefined) ??
      (arg ? undefined : (list.find(x => x.state === 'working') ?? list[0]))
    if (!a) {
      return {
        text: arg
          ? `no agent found for "${arg}". Running agents: ${list.map(x => x.project).join(', ') || 'none'}`
          : 'no agents running right now.',
      }
    }
    await openAgent($, a)
    return { text: `opened ${a.project}'s agent` }
  })

  on('ui.render', { component: 'Pane' }, async ($, e, next) => {
    const rid = String((e as any).requestId ?? '')
    if (rid === PANE) {
      const v = await read($, view)
      return v ? renderAgent($, e, v) : renderBoard($, e)
    }
    if (rid.startsWith(AGENT_PREFIX)) {
      // a pane left over from the older multi-pane version: show a pointer back
      const { Box, Text } = $.ui.resolve(e)
      return (
        <Box>
          <Text dimColor>This view moved into the unigent pane. Close this tab and run /unigent.</Text>
        </Box>
      )
    }
    return next(e)
  })
}
