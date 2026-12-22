import { atom, read, update } from 'claude-code'
import type { Register } from 'claude-code'

import type { Board, LiveAgent, Proj, Row, Sent } from './types'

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
  return c.length > n ? c.slice(0, Math.max(1, n - 1)).join('').trimEnd() + '…' : s
}

function firstSentence(s: string): string {
  const parts = flat(s).match(/[^.!?]+[.!?]+(\s|$)|[^.!?]+$/g) ?? []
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
  return { projects: rows, queued, today: todayCount, at: hhmm(new Date().toISOString()) }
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

/** Before the agent takes the window: how to come back, and the button that opens it. */
function openBanner($: any, e: any, drafts: Record<string, string>, live: LiveAgent[]) {
  const name = drafts['#open'] ?? ''
  if (!name) return null
  const { Box, Text, Button } = $.ui.resolve(e)
  const a = live.find(x => x.name === name) ?? known.get(name)
  if (!a) return null
  return (
    <Box key="open-banner" flexDirection="column" borderStyle="round" borderColor="cyan" paddingX={1} marginBottom={1}>
      <Text color="cyan" bold>
        ⤢ Open {a.project}'s agent in this window
      </Text>
      <Text wrap="wrap">You'll see its whole chat and can type to it directly.</Text>
      <Text wrap="wrap" bold>
        To come back to unigent: press ← (agent list), then Esc.
      </Text>
      <Text wrap="wrap" dimColor>
        Don't pick “unigent” in that list: it's this window, so it reports “already open”. Don't use Ctrl+Z.
      </Text>
      <Box gap={2} marginTop={1}>
        <Button key="open-now" variant="primary" autoFocus onPress={() => {
            void openHere($, a)
          }}>
          Open now
        </Button>
        <Button key="open-cancel" plain onPress={() => update($, draft, d => ({ ...d, '#open': '' }))}>
          <Text dimColor underline>
            cancel
          </Text>
        </Button>
      </Box>
    </Box>
  )
}

/** The how-to-switch banner, shown after `open ⤢` while this orchestrator runs in the background. */
function switchBanner($: any, e: any, drafts: Record<string, string>, live: LiveAgent[]) {
  const name = drafts['#switch'] ?? ''
  if (!name) return null
  const { Box, Text, Button } = $.ui.resolve(e)
  const a = live.find(x => x.name === name) ?? known.get(name)
  if (!a) return null
  return (
    <Box key="switch-banner" flexDirection="column" borderStyle="round" borderColor="cyan" paddingX={1} marginBottom={1}>
      <Text color="cyan" bold>
        ⤢ Talk to {a.project}'s agent in the main window
      </Text>
      <Text wrap="wrap">1. In the main chat, press ← to open the agent list.</Text>
      <Text wrap="wrap">
        2. Pick the one named {clip(a.name, 48)} (its project name is copied, so you can paste it to filter).
      </Text>
      <Text wrap="wrap">3. To come back: press ← again and pick unigent.</Text>
      <Button key="switch-ok" plain onPress={() => update($, draft, d => ({ ...d, '#switch': '' }))}>
        <Text dimColor underline>
          got it
        </Text>
      </Button>
    </Box>
  )
}

// ---- the board ---------------------------------------------------------------------------

async function renderBoard($: any, e: any) {
  const { Box, Text, Button, Input, Markdown } = $.ui.resolve(e)
  const cols: number = e.props?.bodyColumns ?? 70
  const narrow = cols < 60
  const b = await read($, board)
  const open = await read($, expanded)
  const live = await read($, agents)
  const drafts = await read($, draft)
  const seenAt = await read($, seen)
  if (b.noHome) return <Text wrap="wrap">{NO_HOME}</Text>
  const isOpen = (n: string) => open.includes(n)
  const agentsOf = (project: string) => live.filter(a => a.project === project)
  const mainAgent = (project: string) => {
    const list = agentsOf(project)
    return list.find(a => a.state === 'working') ?? list.find(a => a.isCurrent) ?? list[0]
  }

  const toggle = async (key: string) => {
    await update($, expanded, list => (list.includes(key) ? list.filter(x => x !== key) : [...list, key]))
  }
  const copy = async (text: string, press: any) => {
    await $.ui.copy({ text, surface: press?.surface })
    $.ui.toast('copied')
  }
  const runRefresh = async () => {
    await refreshBoard($)
    await refreshAgents($)
    $.ui.toast('refreshed')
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

  const lvl = (l: string) => (!narrow && l && l !== '-' ? l : '')
  // 1-9 open the chats of what's active, in the order shown
  const keyed = [...groups.needs, ...groups.running, ...groups.review].filter(p => mainAgent(p.name)).slice(0, 9)
  const hotkeyFor = (n: string) => {
    const i = keyed.findIndex(p => p.name === n)
    return i >= 0 ? String(i + 1) : undefined
  }
  const room = (indent: number) => Math.max(10, cols - indent)

  // one project's row (+ expansion)
  const projectRow = (p: Proj, k: Kind) => {
    const ag = mainAgent(p.name)
    const look = lookOf(p, k)
    const others = agentsOf(p.name).filter(x => x !== ag)
    const since = p.resultAt || taskStart(p.taskId)
    const startedRun = ag?.startedAt || taskStart(p.taskId)
    const budget = BUDGET_MIN[p.level]
    const when =
      k === 'running'
        ? `running ${age(startedRun)}${budget && !narrow ? ` / ${budget}m` : ''}`
        : k === 'review'
          ? `done ${age(p.resultAt)} ago`
          : since
            ? `${age(since)} ago`
            : ''
    const unread = k === 'review' && p.resultAt > (seenAt[p.name] ?? 0)
    const nextChip = k === 'review' ? `→ ${flat(p.nextStep) || firstSentence(p.summary || p.task)}` : ''
    const doing = ag?.state === 'working' ? ag.last : ''
    const line = isOpen(p.name)
      ? ''
      : k === 'running'
        ? doing && !/^(done|needs input|failed)\b/i.test(doing)
          ? doing
          : 'working…'
        : ''
    return (
      <Box key={`p-${p.name}`} flexDirection="column">
        <Box gap={1}>
          <Button key={`row-${p.name}`} plain onPress={() => toggle(p.name)}>
            <Text color={look.color} bold={k === 'running' || k === 'needs' || unread} dimColor={k === 'other'}>
              {look.mark} {p.name}
              {unread ? ' •' : ''}
            </Text>
          </Button>
          {lvl(p.level) !== '' && <Text color="blue">{lvl(p.level)}</Text>}
          {k === 'idle' && (p.status === 'stopped' || p.status === 'paused') && <Text dimColor>{p.status}</Text>}
          {when !== '' && <Text dimColor>{when}</Text>}
          {ag && !(narrow && k === 'running') && (
            <Button key={`att-${p.name}`} plain hotkey={hotkeyFor(p.name)} onPress={() => {
              void attachAgent($, ag)
            }}>
              <Text color="cyan" bold>
                open ⤢{hotkeyFor(p.name) && !narrow ? ` [${hotkeyFor(p.name)}]` : ''}
              </Text>
            </Button>
          )}
          {ag && !narrow && (
            <Button key={`chat-${p.name}`} plain onPress={() => openAgent($, ag)}>
              <Text dimColor>watch ▸</Text>
            </Button>
          )}
          {k === 'running' && !narrow && (
            <Button
              key={`pause-${p.name}`}
              plain
              onPress={async () => {
                if (isOpen(`pause?:${p.name}`)) {
                  await toggle(`pause?:${p.name}`)
                  void pauseProject($, p.name)
                } else await toggle(`pause?:${p.name}`)
              }}
            >
              <Text color={isOpen(`pause?:${p.name}`) ? 'red' : undefined} dimColor={!isOpen(`pause?:${p.name}`)}>
                {isOpen(`pause?:${p.name}`) ? 'confirm pause?' : 'pause'}
              </Text>
            </Button>
          )}
        </Box>
        {line !== '' && !(narrow && k === 'running') && (
          <Box marginLeft={2}>
            <Text dimColor={k !== 'running'} wrap="truncate-end">
              {clip(line, room(2))}
            </Text>
          </Box>
        )}
        {narrow && k === 'running' && !isOpen(p.name) && (
          <Box marginLeft={2} gap={1}>
            <Text wrap="truncate-end">
              {clip(`${budget ? `${age(startedRun)}/${budget}m · ` : ''}${line}`, room(2) - 7)}
            </Text>
            <Button
              key={`pause-n-${p.name}`}
              plain
              onPress={async () => {
                if (isOpen(`pause?:${p.name}`)) {
                  await toggle(`pause?:${p.name}`)
                  void pauseProject($, p.name)
                } else await toggle(`pause?:${p.name}`)
              }}
            >
              <Text color={isOpen(`pause?:${p.name}`) ? 'red' : undefined} dimColor={!isOpen(`pause?:${p.name}`)}>
                {isOpen(`pause?:${p.name}`) ? 'sure?' : 'pause'}
              </Text>
            </Button>
          </Box>
        )}
        {nextChip !== '' && !isOpen(p.name) && (
          <Box marginLeft={2}>
            <Text color="cyan" wrap="wrap">
              {clip(nextChip, room(2) * 2)}
            </Text>
          </Box>
        )}
        {others.map(o => (
          <Box key={`o-${o.name}`} marginLeft={2} gap={1}>
            <Text dimColor>
              also {o.level} agent · {o.state === 'working' ? 'running' : 'idle'} · started {age(o.startedAt)} ago
            </Text>
            <Button key={`att-${o.name}`} plain onPress={() => {
              void attachAgent($, o)
            }}>
              <Text color="cyan">open ⤢</Text>
            </Button>
          </Box>
        ))}
        {isOpen(p.name) && (
          <Box flexDirection="column" marginLeft={2} marginBottom={1}>
            {p.summary !== '' ? (
              <Markdown text={cutMd(p.summary, 600).text} />
            ) : (
              <Text dimColor>no result yet.</Text>
            )}
            {p.nextStep !== '' && (
              <Text color="cyan" wrap="wrap">
                → {flat(p.nextStep)}
              </Text>
            )}
            {p.branch !== '' && p.branch !== '-' && <Text dimColor>branch {p.branch}</Text>}
            <Box gap={2}>
              {ag && (
                <Button key={`open-${p.name}`} plain onPress={() => openAgent($, ag)}>
                  <Text color="cyan" underline>
                    open chat
                  </Text>
                </Button>
              )}
              {ag && (
                <Button key={`attach-${p.name}`} plain onPress={(press: any) => copy(`claude attach ${ag.id}`, press)}>
                  <Text dimColor underline>
                    copy `claude attach {ag.id}`
                  </Text>
                </Button>
              )}
            </Box>
          </Box>
        )}
      </Box>
    )
  }

  // a project that needs the owner: question + ways to answer in place
  const needsCard = (p: Proj) => {
    const ag = mainAgent(p.name)
    const q = p.question || (p.status === 'failed' ? `failed: ${firstSentence(p.summary || p.task)}` : p.summary)
    const opts = optionsOf(q)
    const asksApproval = /unigent approve|signed approval/i.test(q)
    const dkey = `answer:${p.name}`
    return (
      <Box key={`n-${p.name}`} flexDirection="column" borderStyle="round" borderColor="yellow" paddingX={1}>
        <Box gap={1}>
          <Text color="yellow" bold>
            ▲ {p.name}
          </Text>
          {lvl(p.level) !== '' && <Text color="blue">{lvl(p.level)}</Text>}
          {(() => {
            const t = p.resultAt || taskStart(p.taskId)
            const old = t && Date.now() - t > 24 * 3600 * 1000
            return (
              <Text color={old ? 'red' : undefined} dimColor={!old}>
                waiting {age(t)}
              </Text>
            )
          })()}
          {ag && (
            <Button key={`natt-${p.name}`} plain onPress={() => {
              void attachAgent($, ag)
            }}>
              <Text color="cyan" bold>
                open ⤢
              </Text>
            </Button>
          )}
        </Box>
        {q !== '' && <Markdown text={clip(q, 700)} />}
        {opts.length > 0 && (
          <Box gap={narrow ? 0 : 1} flexDirection={narrow ? 'column' : 'row'}>
            {opts.map(o => (
              <Button
                key={`opt-${p.name}-${o.letter}`}
                onPress={async () => {
                  await update($, draft, d => ({ ...d, [dkey]: o.letter }))
                  void Promise.resolve($.ui.focus({ requestId: PANE, key: `ans-${p.name}` })).catch(() => {})
                  $.ui.toast(`"${o.letter}" is in the answer box: press Enter to send`)
                }}
              >
                {o.label ? `${o.letter} · ${o.label}` : o.letter}
              </Button>
            ))}
          </Box>
        )}
        <Input
          key={`ans-${p.name}`}
          placeholder={
            narrow
              ? 'your answer… (Enter)'
              : opts.length
                ? 'pick above, or type your own answer… (Enter sends)'
                : 'type your answer… (Enter sends)'
          }
          value={drafts[dkey] ?? ''}
          onInput={(v: string) => {
            void update($, draft, d => ({ ...d, [dkey]: v }))
          }}
          onSubmit={(v: string) => {
            void answerProject($, p, v, ag)
          }}
        />
        {asksApproval && (
          <Button
            key={`approve-${p.name}`}
            plain
            onPress={(press: any) => copy(`unigent approve ${p.name} "what you approve"`, press)}
          >
            <Text dimColor underline>
              copy `unigent approve` command (risky steps need your signed approval)
            </Text>
          </Button>
        )}
      </Box>
    )
  }

  const section = (title: string, color: string | undefined, list: Proj[], k: Kind) =>
    list.length > 0 && (
      <Box key={`s-${k}`} flexDirection="column" marginTop={1}>
        <Text color={color} bold>
          {title}
        </Text>
        {list.map(p => projectRow(p, k))}
      </Box>
    )

  const folded = (title: string, list: Proj[], k: Kind, hotkey: string) =>
    list.length > 0 && (
      <Box key={`f-${k}`} flexDirection="column" marginTop={k === 'idle' || !groups.idle.length ? 1 : 0}>
        <Button key={`fold-${k}`} plain hotkey={hotkey} onPress={() => toggle(`#${k}`)}>
          <Text dimColor bold>
            {isOpen(`#${k}`) ? '▾' : '▸'} {title} ({list.length})
          </Text>
        </Button>
        {isOpen(`#${k}`) && list.map(p => projectRow(p, k))}
      </Box>
    )

  const counts = [
    groups.needs.length ? { t: narrow ? `▲${groups.needs.length}` : `▲ ${groups.needs.length} need you`, c: 'yellow' } : null,
    groups.running.length ? { t: narrow ? `●${groups.running.length}` : `● ${groups.running.length} running`, c: 'green' } : null,
    groups.review.length ? { t: narrow ? `✓${groups.review.length}` : `✓ ${groups.review.length} to review`, c: 'cyan' } : null,
  ].filter(Boolean) as { t: string; c: string }[]

  return (
    <Box flexDirection="column">
      {openBanner($, e, drafts, live)}
      {switchBanner($, e, drafts, live)}
      <Box gap={2}>
        <Text bold>unigent</Text>
        {counts.length === 0 ? (
          <Text dimColor>all quiet</Text>
        ) : (
          counts.map(c => (
            <Text key={`c-${c.t}`} color={c.c}>
              {c.t}
            </Text>
          ))
        )}
        <Button key="refresh" plain hotkey="r" onPress={() => {
            void runRefresh()
          }}>
          <Text dimColor>{b.at} ↻</Text>
        </Button>
      </Box>

      {groups.needs.length > 0 && (
        <Box flexDirection="column" marginTop={1}>
          {groups.needs.map(needsCard)}
        </Box>
      )}
      {section('RUNNING', 'green', groups.running, 'running')}
      {section('TO REVIEW', 'cyan', groups.review, 'review')}
      {folded('IDLE', groups.idle, 'idle', 'i')}
      {folded('OTHER', groups.other, 'other', 'o')}

      <Box gap={1} marginTop={1}>
        {groups.needs.length > 0 && (
          <Button
            key="jump-answer"
            plain
            hotkey="n"
            onPress={() => {
              const first = groups.needs[0]
              if (first) void Promise.resolve($.ui.focus({ requestId: PANE, key: `ans-${first.name}` })).catch(() => {})
            }}
          >
            <Text dimColor>n answer ·</Text>
          </Button>
        )}
        {!narrow && (
          <Text dimColor>
            {keyed.length ? `${keyed.length === 1 ? '1' : `1-${keyed.length}`} open in chat · ` : ''}r refresh ·
          </Text>
        )}
        <Text dimColor>
          {b.today} today · queue {b.queued === 0 ? 'empty' : b.queued} ·
        </Text>
        <Button key="cleanup" plain onPress={() => {
            void runCleanup()
          }}>
          <Text dimColor underline>
            cleanup
          </Text>
        </Button>
      </Box>
    </Box>
  )
}

// ---- one agent, as a chat ---------------------------------------------------------------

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

async function renderAgent($: any, e: any, name: string) {
  const { Box, Text, Button, Input, Markdown, Progress } = $.ui.resolve(e)
  const cols: number = e.props?.bodyColumns ?? 70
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
        <Button key="back-missing" plain onPress={() => backToBoard($)}>
          <Text color="cyan">← board</Text>
        </Button>
        <Text dimColor>This agent isn't listed any more: its session has ended.</Text>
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

  // the same state the board shows for this project
  const bd = await read($, board)
  const proj = bd.projects.find(p => p.name === a.project)
  const k: Kind = proj ? kindOf(proj, a) : a.state === 'working' ? 'running' : isWaiting(a) ? 'needs' : 'idle'
  const working = k === 'running'
  const waiting = k === 'needs'
  const stateWord =
    k === 'running' ? 'running' : k === 'needs' ? 'waiting for you' : k === 'review' ? 'done · to review' : 'idle'
  const stateColor = LOOK[k].color ?? 'gray'
  const stateMark = LOOK[k].mark === '·' ? '◌' : LOOK[k].mark
  const youRows = rows.filter(r => r.kind === 'you')
  // full detail only for the conversation since your last message; older turns fold away
  const all_ = toBlocks(rows)
  const lastYouIdx = all_.map(b => b.t).lastIndexOf('you')
  const splitAt = lastYouIdx >= 0 ? lastYouIdx : Math.max(0, all_.length - 8)
  const histKey = `hist:${name}`
  const showHist = isOpen(histKey)
  const firstShown = showHist ? Math.max(0, all_.length - 80) : splitAt
  const blocks = all_.slice(firstShown)
  const lastResultIdx = all_.map(b => b.t).lastIndexOf('result')
  const hidden = all_.slice(0, splitAt)
  const hiddenTurns = hidden.filter(b => b.t !== 'tools').length
  const hiddenTools = hidden.reduce((n, b) => n + (b.t === 'tools' ? b.rows.filter(r => r.kind === 'tool').length : 0), 0)
  const hiddenSince = hidden.find(b => b.ts)?.ts ?? ''
  const latest = lastResultIdx >= 0 ? all_[lastResultIdx] : undefined
  const verdict =
    latest && latest.t === 'result'
      ? { st: block(latest.text, 'Status') || 'result', next: flat(block(latest.text, 'Next step')) }
      : undefined
  const lastAt = rows.at(-1)?.ts ?? ''
  const lastTool = [...rows].reverse().find(r => r.kind === 'tool')

  // local echo only until the transcript has the message
  const inTranscript = (t: string) => youRows.some(r => stripRelay(r.text).includes(t))
  const pending = (outbox[name] ?? []).filter(s => s.status === 'failed' && !inTranscript(s.text))
  const failed = pending.filter(s => s.status === 'failed').at(-1)

  const goalKey = `goal:${name}`
  const toolsKey = (i: number) => `tools:${name}:${i}`

  const speaker = (who: string, ts: string, color: string, i: number) => (
    <Box key={`h-${i}`} gap={1} marginTop={1}>
      <Text color={color} bold>
        {who}
      </Text>
      {ts !== '' && <Text dimColor>{ts}</Text>}
    </Box>
  )

  const drawBlock = (bk: Block, li: number) => {
    const i = li + firstShown // index in the whole conversation: keys stay stable
    const prev = all_[i - 1]
    const sameSpeaker =
      prev && ((prev.t === 'you') === (bk.t === 'you')) && !(bk.t === 'you') && prev.t !== 'result'
    if (bk.t === 'you') {
      return (
        <Box key={`b-${i}`} flexDirection="column">
          {speaker('you', bk.ts, 'cyan', i)}
          <Box marginLeft={2}>
            <Text wrap="wrap">{bk.text}</Text>
          </Box>
        </Box>
      )
    }
    if (bk.t === 'agent') {
      return (
        <Box key={`b-${i}`} flexDirection="column">
          {!sameSpeaker && speaker('agent', bk.ts, 'magenta', i)}
          <Box marginLeft={2}>
            <Markdown text={clip(bk.text, 1500)} />
          </Box>
        </Box>
      )
    }
    if (bk.t === 'result') {
      const st = block(bk.text, 'Status') || 'result'
      const sum = block(bk.text, 'Summary')
      const next = block(bk.text, 'Next step')
      const ok = /done/i.test(st)
      const cardKey = `card:${name}:${i}`
      if (i !== lastResultIdx && !isOpen(cardKey)) {
        // an older result: one line, open on demand
        return (
          <Box key={`b-${i}`} marginTop={1}>
            <Button key={`cb-${name}-${i}`} plain onPress={() => toggle(cardKey)}>
              <Text color={ok ? 'green' : 'yellow'} dimColor wrap="truncate-end">
                {clip(`${ok ? '✓' : '▲'} ${st} ${bk.ts} · ${firstSentence(sum || bk.text)}`, cols - 4)} ▸
              </Text>
            </Button>
          </Box>
        )
      }
      const rest = bk.text
        .split('\n')
        .filter(l => !/^\s*(#\s*Task result|Status:|Summary:|Next step:|Evidence:|Files changed:|Branch:|Open questions:)/i.test(l))
        .join('\n')
        .trim()
      return (
        <Box
          key={`b-${i}`}
          flexDirection="column"
          borderStyle="round"
          borderColor={ok ? 'green' : 'yellow'}
          paddingX={1}
          marginTop={1}
        >
          <Box gap={1}>
            <Text color={ok ? 'green' : 'yellow'} bold>
              {ok ? '✓' : '▲'} {st}
            </Text>
            {bk.ts !== '' && <Text dimColor>{bk.ts}</Text>}
            {i !== lastResultIdx && (
              <Button key={`cc-${name}-${i}`} plain onPress={() => toggle(cardKey)}>
                <Text dimColor>fold ▴</Text>
              </Button>
            )}
          </Box>
          {sum !== '' && <Markdown text={sum} />}
          {rest !== '' && isOpen(`${cardKey}:more`) && <Markdown text={rest} />}
          {rest !== '' && (
            <Button key={`cm-${name}-${i}`} plain onPress={() => toggle(`${cardKey}:more`)}>
              <Text dimColor underline>
                {isOpen(`${cardKey}:more`)
                  ? 'less ▴'
                  : `▸ ${Math.max(1, rest.split('\n').filter(l => /^\s*([-*•]|\d+\.)\s/.test(l)).length)} more point${
                      rest.split('\n').filter(l => /^\s*([-*•]|\d+\.)\s/.test(l)).length === 1 ? '' : 's'
                    }`}
              </Text>
            </Button>
          )}
          {next !== '' && (
            <Text color="cyan" wrap="wrap">
              → {flat(next)}
            </Text>
          )}
        </Box>
      )
    }
    // a run of tool calls, folded
    const calls = bk.rows.filter(r => r.kind === 'tool')
    const errs = bk.rows.filter(r => r.kind === 'result' && r.isError).length
    const names = new Map<string, number>()
    for (const c of calls) {
      const n = c.text.split(' · ')[0] ?? 'tool'
      names.set(n, (names.get(n) ?? 0) + 1)
    }
    const summary = [...names].map(([n, c]) => (c > 1 ? `${n}×${c}` : n)).join(' ')
    const lastCall = calls.at(-1)?.text.split(' · ').slice(1).join(' · ') ?? ''
    const k = toolsKey(i)
    const isLastBlock = i === all_.length - 1
    return (
      <Box key={`b-${i}`} flexDirection="column" marginLeft={2}>
        <Button key={`tb-${name}-${i}`} plain onPress={() => toggle(k)}>
          <Text dimColor={!errs} color={errs ? 'red' : undefined} wrap="truncate-end">
            {clip(
              `${isOpen(k) ? '▾' : '▸'} ${calls.length} tool${calls.length === 1 ? '' : 's'} · ${summary}${
                errs ? ` · ✕ ${errs} failed` : ''
              }${lastCall && (isLastBlock || calls.length === 1) ? ` · ${lastCall}` : ''}`,
              cols - 3,
            )}
          </Text>
        </Button>
        {isOpen(k) &&
          bk.rows
            .filter(r => !(calls.length === 1 && r.kind === 'tool'))
            .map((r, j) => (
            <Box key={`tr-${i}-${j}`} marginLeft={2}>
              <Text
                dimColor={r.kind === 'result' && !r.isError}
                color={r.isError ? 'red' : r.kind === 'tool' ? 'magenta' : undefined}
                wrap="truncate-end"
              >
                {clip(r.kind === 'tool' ? r.text : `↳ ${r.text}`, cols - 5)}
              </Text>
            </Box>
            ))}
      </Box>
    )
  }

  const taskAge = age(taskStart(a.taskId))

  return (
    <Box flexDirection="column">
      {openBanner($, e, drafts, list)}
      {switchBanner($, e, drafts, list)}
      <Box gap={1}>
        <Button key="back" plain hotkey="b" onPress={() => backToBoard($)}>
          <Text color="cyan">← board</Text>
        </Button>
        <Text color={stateColor} bold>
          {stateMark} {a.project}
        </Text>
        <Text color="blue">{a.level}</Text>
        <Text color={stateColor}>{stateWord}</Text>
        <Text dimColor>
          · task {taskAge}
          {lastAt ? ` · last ${lastAt}` : ''}
        </Text>
        {working && (
          <Button
            key="pause-chat"
            plain
            onPress={async () => {
              if (isOpen(`pause?:${a.project}`)) {
                await toggle(`pause?:${a.project}`)
                void pauseProject($, a.project)
              } else await toggle(`pause?:${a.project}`)
            }}
          >
            <Text color={isOpen(`pause?:${a.project}`) ? 'red' : undefined} dimColor={!isOpen(`pause?:${a.project}`)}>
              {isOpen(`pause?:${a.project}`) ? 'confirm pause?' : 'pause'}
            </Text>
          </Button>
        )}
      </Box>
      {verdict && !working && (showHist || lastResultIdx < splitAt) && (
        <Text color={/done/i.test(verdict.st) ? 'cyan' : 'yellow'} wrap="wrap">
          {clip(`${/done/i.test(verdict.st) ? '✓' : '▲'} ${verdict.st}${verdict.next ? ` → ${verdict.next}` : ''}`, (cols - 2) * 2)}
        </Text>
      )}
      {a.goal !== '' && (
        <Button key="goal" plain onPress={() => toggle(goalKey)}>
          {isOpen(goalKey) ? (
            <Text dimColor wrap="wrap">
              goal: {flat(a.goal)} ▴
            </Text>
          ) : (
            <Text dimColor wrap="truncate-end">
              {clip(`goal: ${flat(a.goal)}`, cols - 2)} ▸
            </Text>
          )}
        </Button>
      )}
      <Text dimColor>{'─'.repeat(Math.max(10, cols))}</Text>

      {rows.length === 0 && <Text dimColor>loading the conversation…</Text>}
      {hiddenTurns > 0 && (
        <Button key="hist" plain onPress={() => toggle(histKey)}>
          <Text dimColor underline>
            {showHist
              ? `▾ hide earlier turns`
              : `▴ ${hiddenTurns} earlier turn${hiddenTurns === 1 ? '' : 's'}${hiddenSince ? ` · since ${hiddenSince}` : ''}${
                  hiddenTools ? ` · ${hiddenTools} tools` : ''
                }`}
          </Text>
        </Button>
      )}
      {blocks.map(drawBlock)}

      {pending.map(s => (
        <Box key={`s-${s.at}`} flexDirection="column">
          <Box gap={1} marginTop={1}>
            <Text color={s.status === 'failed' ? 'red' : 'cyan'} bold>
              you
            </Text>
            <Text dimColor>
              {s.status === 'sending' ? 'sending…' : s.status === 'failed' ? 'not sent' : `sent · ${s.note ?? ''}`}
            </Text>
          </Box>
          <Box marginLeft={2}>
            <Text wrap="wrap" dimColor={s.status !== 'failed'}>
              {s.text}
            </Text>
          </Box>
        </Box>
      ))}
      {failed && (
        <Box flexDirection="column" marginLeft={2}>
          <Text color="red" wrap="wrap">
            ✕ {/^not sent/.test(friendly(failed.note ?? '')) ? '' : 'not sent: '}
            {friendly(failed.note ?? '')}
          </Text>
          {isOpen(`err:${name}`) && (
            <Text dimColor wrap="wrap">
              {failed.note}
            </Text>
          )}
          <Box gap={2}>
            <Button key="err-details" plain onPress={() => toggle(`err:${name}`)}>
              <Text dimColor underline>
                details
              </Text>
            </Button>
            <Button key="retry" plain onPress={() => {
              void sendToAgent($, a, failed.text)
            }}>
              <Text color="cyan" underline>
                retry
              </Text>
            </Button>
            <Button key="copy-failed" plain onPress={(press: any) => copy(failed.text, press)}>
              <Text dimColor underline>
                copy text
              </Text>
            </Button>
          </Box>
        </Box>
      )}

      {(() => {
        const last = (outbox[name] ?? []).at(-1)
        if (!last || last.status === 'failed') return null
        return (
          <Box marginTop={1}>
            <Text dimColor wrap="truncate-end">
              {clip(
                `you sent “${flat(last.text)}” · ${last.status === 'sending' ? 'sending…' : `delivered ${hhmm(new Date(last.at).toISOString())}${last.note ? ` (${last.note})` : ''}`}`,
                cols - 2,
              )}
            </Text>
          </Box>
        )
      })()}
      <Box marginTop={1}>
        {working ? (
          <Progress label={clip(`working${lastTool ? ' · ' + lastTool.text : ''}`, cols - 4)} />
        ) : waiting ? (
          <Text color="yellow">▲ it asked you something: open it, or answer below</Text>
        ) : (
          <Text dimColor>{k === 'review' ? '✓ finished · a message continues the task' : '◌ idle · a message continues the task'}</Text>
        )}
      </Box>
      <Box marginTop={1} gap={2}>
        <Button key="attach-main" variant="primary" hotkey="o" onPress={() => {
              void attachAgent($, a)
            }}>
          ⤢ Open in main chat (o)
        </Button>
        <Text dimColor>talk to it directly · back: ← then Esc</Text>
      </Box>
      <Input
        key={`msg-${a.id}`}
        label="quick message"
        placeholder={`one-line message to ${a.project}… (Enter sends)`}
        value={drafts[name] ?? ''}
        submitLabel="send"
        onInput={(v: string) => {
          void update($, draft, d => ({ ...d, [name]: v }))
        }}
        onSubmit={(v: string) => {
          void sendToAgent($, a, v)
        }}
      />
      <Box gap={2}>
        <Button key="attach" plain onPress={(press: any) => copy(`claude attach ${a.id}`, press)}>
          <Text dimColor underline>
            copy attach cmd
          </Text>
        </Button>
        <Text dimColor>· b = board</Text>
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
