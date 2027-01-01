import { atom, read, update } from 'claude-code'
import type { EngineInterface, Register } from 'claude-code'

import {
  HIGHLIGHT,
  LABEL_W,
  PREFIX,
  TABS,
  TITLE_STEP_MS,
  activityWords,
  age,
  basenames,
  block,
  clip,
  closeLines,
  columnsOf,
  toolCounts,
  toolText,
  cutCell,
  datedRows,
  detailOf,
  finishedOf,
  firstSentence,
  fit,
  fitLeft,
  flat,
  grouped,
  indexOf,
  isWaiting,
  itemsOf,
  kindOf,
  labelOf,
  parseClosable,
  plain,
  titleCells,
  titleColour,
  treeOf,
  wordClip,
  layoutDetail,
  prose,
  runOf,
  sectionOf,
  tidy,
  wrapLines,
} from './model'
import { elements } from './vscode'
import type { Col, Data, Item, Kind, Run, TabId } from './model'
import type { Board, Closable, Closing, Helper, LiveAgent, Lists, Nav, Proj, OtherSession, Row, Sent, TaskDoc } from './types'

// The live board: a pane over unigent's registry, task results and running sessions. It reads the
// owner's home and acts only through the plugin's own `unigent` command; approvals stay with
// `unigent approve`, run by the owner.

// ---- constants & state ---------------------------------------------------------

// not 'unigent-board': the panel's old local copy uses that id and draws over whatever has it
const PANE = 'unigent-live'
const OLD_PANE = 'unigent-board'
/** The plugin name of that old local copy. */
const OLD_COPY = 'unigent-board'
// the dock width asked for, in body columns. The host caps it at 45% of the terminal, and a width the
// owner dragged wins and is kept: asking for more than any terminal has leaves only the host's ceiling.
// Every open sets it anew, so every open passes it.
const PANE_COLUMNS = 500
const AGENT_PREFIX = 'ag-'
const NO_HOME = 'unigent home not set up: run /unigent:setup'

const board = atom(
  { plugin: 'unigent', key: 'board' } as const,
  { projects: [], queued: 0, today: 0, at: '' } as Board,
  { shape: 'board-6' },
)
const expanded = atom({ plugin: 'unigent', key: 'expanded' } as const, [] as string[], {
  shape: 'expanded-1',
})
const agents = atom({ plugin: 'unigent', key: 'agents' } as const, [] as LiveAgent[], {
  shape: 'agents-6',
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
/** which view the board's main area shows: projects (the default), ledger, queue, questions */
const tab = atom({ plugin: 'unigent', key: 'tab' } as const, 'projects' as string, { shape: 'tab-1' })
/** ledger and queue rows, as cells read from their files */
const lists = atom({ plugin: 'unigent', key: 'lists' } as const, { ledger: [], queue: [] } as Lists, {
  shape: 'lists-1',
})
/** the selected row of each view, and the row whose detail shows */
const nav = atom({ plugin: 'unigent', key: 'nav' } as const, { sel: {}, open: null } as Nav, { shape: 'nav-1' })
/** which sessions may be closed, as `unigent close <project> --list` answered */
const closable = atom(
  { plugin: 'unigent', key: 'closable' } as const,
  {} as Record<string, Record<string, Closable>>,
  { shape: 'closable-1' },
)
const taskdocs = atom({ plugin: 'unigent', key: 'taskdocs' } as const, {} as Record<string, TaskDoc>, {
  shape: 'taskdocs-1',
})
const closing = atom({ plugin: 'unigent', key: 'closing' } as const, null as Closing | null, { shape: 'closing-1' })
/** "unigent" in two rows of half blocks */
const BANNER = ['█ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀', '█▄█ █ ▀█ █ █▄█ ██▄ █ ▀█  █ ']
const BANNER_W = 27
const BANNER_KEYS = ['title-0', 'title-1']
/** where the terminal cannot say whether it has the focus: the title rests after this much quiet */
const TITLE_IDLE_STEPS = (5 * 60000) / TITLE_STEP_MS

// module caches: they reset on reload, and the next poll refills them
const transcriptPath = new Map<string, string>()
/** when each transcript was last written, epoch ms */
const writtenAt = new Map<string, number>()
/** what each transcript's latest reply ran on */
const ran = new Map<string, Run>()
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
/** the key of the element the focus ring is on, as the panel last heard; '' when none */
let ring = ''
/** each view's first drawn row, and how many rows the last list had room for */
const tops = new Map<string, number>()
let pageRows = 10
/** the owner's private home and user directory, set by locate() */
let home = ''
let userHome = ''

/** Start the refresh timers once per session: at start for the orchestrator, on first /unigent elsewhere. */
async function startPolling($: EngineInterface) {
  if (polling) return
  polling = true
  await refreshBoard($)
  void refreshAgents($)
  $.clock.every(6000, async () => {
    await refreshBoard($)
    await refreshAgents($)
    await refreshClosable($)
    await refreshTaskDoc($)
    await retireSwitch($)
    // a panel that was hidden and shows again moves again
    startTitle($)
  })
  $.clock.every(2500, () => refreshStreams($))
}

// ---- the moving title ------------------------------------------------------------------
// Only the banner's two Rasters are repainted ($.ui.blit): nothing is redrawn, so the list, the
// selection and a half-typed answer are not touched.

let titleTimer: { cancel: () => void } | undefined
let titleStep = 0
/** true while the panel's last terminal drawing holds the moving banner */
let titleDrawn = false
/** steps since the owner last did something here */
let titleQuiet = 0
let titlePainting = false

function stopTitle() {
  titleTimer?.cancel()
  titleTimer = undefined
}

/** Run the timer if a banner is drawn; the next step stops it again when nobody can see it. */
function startTitle($: EngineInterface) {
  if (titleTimer || !titleDrawn) return
  try {
    titleTimer = $.clock.every(TITLE_STEP_MS, () => void paintTitle($))
  } catch {}
}

function touchTitle($: EngineInterface) {
  titleQuiet = 0
  startTitle($)
}

async function paintTitle($: EngineInterface) {
  if (titlePainting) return
  titlePainting = true
  try {
    let focus: string | undefined
    try {
      focus = await read($, { plugin: 'engine', key: 'focus' } as const)
    } catch {}
    const pane = (await $.ui.panes()).find((p: any) => p.id === PANE)
    const unseen = !pane?.isShown || !pane.isPlaced || focus === 'blurred'
    if (unseen || !titleDrawn || (focus !== 'focused' && titleQuiet >= TITLE_IDLE_STEPS)) return stopTitle()
    titleStep++
    titleQuiet++
    for (const [row, key] of BANNER_KEYS.entries()) {
      const r = await $.ui.blit({ requestId: PANE, key, cells: titleCells(BANNER[row]!, titleStep) })
      // not mounted any more, or another size: the next drawing starts it again
      if (r?.deny) return stopTitle()
    }
  } catch {
    stopTitle()
  } finally {
    titlePainting = false
  }
}

// a unigent task session is named <project>-<yyyymmdd-hhmm-slug>-L<n>
const NAME_RE = /^(.+?)-(\d{8}-\d{4}-.+)-(L[0-3])$/

// ---- text helpers ------------------------------------------------------------------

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

/** "HH:MM" seen today (or yesterday, if that is in the future) as epoch ms. */
function clockToday(hm: string): number {
  const m = /^(\d{2}):(\d{2})$/.exec(hm)
  if (!m) return 0
  const d = new Date()
  d.setHours(+m[1]!, +m[2]!, 0, 0)
  if (d.getTime() > Date.now() + 60000) d.setDate(d.getDate() - 1)
  return d.getTime()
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

// ---- reading unigent's state -----------------------------------------------------

/** The private home, found the way scripts/paths.py finds it; '' when not set up. Read again on every
 * refresh, so running /unigent:setup needs no reload. */
async function locate($: EngineInterface): Promise<string> {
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
async function unigent($: EngineInterface, args: string[], timeoutMs: number): Promise<any> {
  return $.process.run(['bash', `${$.plugin.root}/bin/unigent`, ...args], { cwd: home || undefined, timeoutMs })
}

async function readResult($: EngineInterface, path: string, taskId: string): Promise<Partial<Proj>> {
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

/** unigent's record of a project's other open sessions (projects/<name>/sessions, written by reg.py). */
async function readOthers($: EngineInterface, p: Proj): Promise<OtherSession[]> {
  let text = ''
  try {
    text = String(await $.fs.read(`${home}/projects/${p.name}/sessions`))
  } catch {
    return []
  }
  const out: OtherSession[] = []
  for (const line of text.split('\n')) {
    const [session = '', taskId = '', level = '', status = ''] = line.split('\t').map(s => s.trim())
    if (!session || session === '-' || session === p.session) continue
    out.push({ ...(await readResult($, p.path, taskId)), session, taskId, level, status })
  }
  return out
}

/** A task's brief, and the newest result.md: a running task writes it in its worktree first. */
async function readTaskDoc($: EngineInterface, path: string, taskId: string): Promise<TaskDoc> {
  const folders = [`${path}/.git/unigent/tasks/${taskId}`, `${path}/.agent/tasks/${taskId}`]
  try {
    for (const w of await $.fs.list(`${path}/.claude/worktrees`))
      if (w.kind === 'dir') folders.push(`${path}/.claude/worktrees/${w.name}/.agent/tasks/${taskId}`)
  } catch {}
  let brief = ''
  let result = ''
  let resultAt = 0
  for (const dir of folders) {
    if (!brief)
      try {
        brief = String(await $.fs.read(`${dir}/brief.md`))
      } catch {}
    try {
      const at = (await $.fs.stat(`${dir}/result.md`)).mtimeMs
      if (at > resultAt || !result) {
        result = String(await $.fs.read(`${dir}/result.md`))
        resultAt = at
      }
    } catch {}
  }
  return {
    goal: sectionOf(brief, 'Goal').slice(0, 2000),
    doneWhen: sectionOf(brief, 'Done when').slice(0, 4000),
    resultStatus: block(result, 'Status').toLowerCase(),
    resultSummary: sectionOf(result, 'Summary').slice(0, 1500),
    question: sectionOf(result, 'Question').slice(0, 1500),
    resultAt,
  }
}

async function loadTaskDoc($: EngineInterface, item: Item) {
  const g = item.task
  const p = item.project
  if (!g?.taskId || !p?.path) return
  try {
    const doc = await readTaskDoc($, p.path, g.taskId)
    await update($, taskdocs, m => ({ ...m, [`${p.name}/${g.taskId}`]: doc }))
  } catch {}
}

/** The open task detail's files, read again: its result may have arrived. */
async function refreshTaskDoc($: EngineInterface) {
  try {
    const { opened } = await snapshot($)
    if (opened?.task) await loadTaskDoc($, opened)
  } catch {}
}

async function buildBoard($: EngineInterface): Promise<Board> {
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
      base: c[12] === '-' ? '' : (c[12] ?? ''),
      ...(c[10] && c[10] !== '-' && c[10] !== 'claude' ? { tool: c[10] } : {}),
    })
  }
  for (const p of rows) {
    Object.assign(p, await readResult($, p.path, p.taskId))
    const others = await readOthers($, p)
    if (others.length) p.others = others
  }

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
async function buildLists($: EngineInterface): Promise<Lists> {
  const out: Lists = { ledger: [], queue: [] }
  if (!home) return out
  const dated = async (file: string): Promise<string[][]> => {
    try {
      return datedRows(String(await $.fs.read(`${home}/${file}`)))
    } catch {
      return []
    }
  }
  out.ledger = (await dated('ledger.md')).slice(-50).reverse()
  out.queue = await dated('queue.md')
  return out
}

async function findTranscript($: EngineInterface, sessionId: string): Promise<string> {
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

async function tailRows($: EngineInterface, sessionId: string, max: number, want: number): Promise<Row[]> {
  const p = await findTranscript($, sessionId)
  if (!p) return []
  try {
    const { size, mtimeMs } = await $.fs.stat(p)
    writtenAt.set(sessionId, mtimeMs)
    const offset = Math.max(0, size - want)
    const txt: string = await $.fs.read(p, { offset, length: size - offset })
    const body = offset > 0 ? txt.slice(txt.indexOf('\n') + 1) : txt
    // a tail with no reply in it keeps what an earlier read found
    const run = runOf(body)
    if (run) ran.set(sessionId, run)
    return parseRows(body, max)
  } catch {
    return []
  }
}

async function goalOf($: EngineInterface, projPath: string, taskId: string): Promise<string> {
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

/** when each helper's transcript began, and what its meta file said at its last change */
const helperStart = new Map<string, number>()
const helperMeta = new Map<string, { at: number; meta: any }>()
const HELPER_QUIET_MS = 600000

/** A helper's name is its role: the plugin's own, or what Claude Code's built-in types do. */
function roleOf(type: string): string {
  const t = type.replace(/^.*:/, '').toLowerCase()
  if (t === 'explore') return 'researcher'
  if (t === 'plan') return 'planner'
  return !t || t === 'general-purpose' || t === 'claude' ? 'helper' : t
}

/** Which tasks each session was given, oldest first, from the ledger: a follow-up keeps a session's
 * name but moves it to a new task, and a helper belongs to the task running when it started. */
async function taskHistory($: EngineInterface): Promise<Map<string, { at: number; taskId: string }[]>> {
  const out = new Map<string, { at: number; taskId: string }[]>()
  let rows: string[][] = []
  try {
    rows = datedRows(String(await $.fs.read(`${home}/ledger.md`)))
  } catch {}
  for (const [day, time, taskId = '', project, , , event = '', outcome = ''] of rows) {
    if (!['dispatched', 'followup', 'followup-ready', 'replied'].includes(event) || !/^\d{8}-\d{4}-/.test(taskId)) continue
    // "id (message, in place)", or "old->new" when the session was resumed as another
    const m = /^([^\s-]+)(?:->([^\s-]+))?/.exec(outcome)
    if (!m) continue
    const key = `${project}/${m[2] ?? m[1]}`
    out.set(key, [...(out.get(key) ?? []), { at: new Date(`${day}T${time}`).getTime(), taskId }])
  }
  return out
}

/** The subagents a session started: Claude Code keeps a meta file and a transcript for each beside the
 * session's own transcript. Only read, and nothing is listed that has no such file. */
async function helpersOf($: EngineInterface, sessionId: string, leadWorking: boolean): Promise<Helper[]> {
  const transcript = await findTranscript($, sessionId)
  if (!transcript) return []
  const dir = `${transcript.replace(/\.jsonl$/, '')}/subagents`
  let names: string[] = []
  try {
    if (!(await $.fs.exists(dir))) return []
    names = (await $.fs.list(dir)).map((f: any) => String(f.name)).filter((n: string) => n.endsWith('.meta.json'))
  } catch {
    return []
  }
  const out: Helper[] = []
  for (const name of names) {
    const id = name.replace(/\.meta\.json$/, '')
    const log = `${dir}/${id}.jsonl`
    try {
      const at = (await $.fs.stat(`${dir}/${name}`)).mtimeMs
      let cached = helperMeta.get(log)
      if (!cached || cached.at !== at) {
        cached = { at, meta: JSON.parse(await $.fs.read(`${dir}/${name}`)) }
        helperMeta.set(log, cached)
      }
      const { meta } = cached
      let lastAt = at
      let startedAt = helperStart.get(log) ?? 0
      try {
        const info = await $.fs.stat(log)
        lastAt = info.mtimeMs
        if (!startedAt) {
          const head: string = await $.fs.read(log, { offset: 0, length: Math.min(info.size, 65536) })
          startedAt = Date.parse(/"timestamp":"([^"]+)"/.exec(head)?.[1] ?? '') || 0
          if (startedAt) helperStart.set(log, startedAt)
        }
      } catch {}
      try {
        const { size } = await $.fs.stat(log)
        const from = Math.max(0, size - 120000)
        const run = runOf(String(await $.fs.read(log, { offset: from, length: size - from })))
        if (run) ran.set(log, run)
      } catch {}
      const quiet = Date.now() - lastAt
      const working = quiet < QUIET_MS || (leadWorking && quiet < HELPER_QUIET_MS)
      out.push({
        id,
        role: roleOf(String(meta.agentType ?? '')),
        what: flat(String(meta.description ?? '')),
        state: meta.finished === true ? 'done' : working ? 'working' : 'idle',
        startedAt: startedAt || lastAt,
        lastAt,
        ...ran.get(log),
      })
    } catch {}
  }
  return out.sort((a, b) => a.startedAt - b.startedAt)
}

/** The project whose folder holds `cwd`, the deepest one when folders nest. */
function projectAt(projects: Proj[], cwd: string): Proj | undefined {
  const norm = (s: string) => s.replace(/\\/g, '/').replace(/\/+$/, '')
  const at = norm(cwd)
  return projects
    .filter(p => p.path && (at === norm(p.path) || at.startsWith(`${norm(p.path)}/`)))
    .sort((a, b) => b.path.length - a.path.length)[0]
}

/** The running agy sessions, from unigent's state files (agy has no listing of its own). */
async function agySessions($: EngineInterface, projects: Proj[]): Promise<any[]> {
  const out: any[] = []
  if (!home) return out
  try {
    for (const f of await $.fs.list(`${home}/.unigent/agy`)) {
      if (!f.name.endsWith('.json')) continue
      const s = JSON.parse(await $.fs.read(`${home}/.unigent/agy/${f.name}`))
      // a runner that died without a word (a restart) leaves "working" behind: the registry knows better after status
      const on = projects.some(p => (p.session === s?.id && p.status === 'working') || p.others?.some(o => o.session === s?.id && o.status === 'working'))
      if (s?.state === 'working' && !s.removed && on) out.push({ ...s, kind: 'background', tool: 'agy' })
    }
  } catch {}
  return out
}

async function listAgents($: EngineInterface, projects: Proj[]): Promise<LiveAgent[]> {
  const r = await $.process.run(['claude', 'agents', '--json'], { timeoutMs: 25000 })
  let items: any[] = []
  try {
    const d = JSON.parse(String(r.stdout ?? ''))
    items = Array.isArray(d) ? d : (d?.agents ?? d?.sessions ?? [])
  } catch {
    return []
  }
  items = [...items, ...(await agySessions($, projects))]
  const byName = new Map<string, LiveAgent>()
  const history = await taskHistory($)
  for (const e of items) {
    if (mySessionId && e?.sessionId === mySessionId) {
      selfBackground = e.kind === 'background'
      continue
    }
    if (!e?.sessionId) continue
    const m = NAME_RE.exec(String(e.name ?? ''))
    // any other open session counts when it runs in a project's folder (never the home: that is the orchestrator)
    const proj = m ? projects.find(p => p.name === m[1]) : projectAt(projects, String(e.cwd ?? ''))
    if (!m && (!proj || String(e.cwd) === home)) continue
    const project = m?.[1] ?? proj!.name
    const level = m?.[3] ?? ''
    const shortId = String(e.id ?? String(e.sessionId).slice(0, 8))
    // unigent's record of this session: the project's row, or one of its other open sessions
    const rec = !m || !proj ? undefined : proj.session === shortId ? proj : proj.others?.find(o => o.session === shortId)
    const isCurrent = !!rec
    const given = m ? (history.get(`${project}/${shortId}`) ?? []) : []
    // the task it is on now; a follow-up keeps the session's name, so the ledger and registry know better
    const named = m?.[2] ?? ''
    const registered = rec && /^\d{8}-\d{4}-/.test(rec.taskId) ? rec.taskId : ''
    const taskId = given.at(-1)?.taskId ?? (registered || named)
    const goal = proj && taskId ? await goalOf($, proj.path, taskId) : ''
    const rows = await tailRows($, String(e.sessionId), 40, 120000)
    const res = [...rows].reverse().find(x => x.kind === 'text' && /^(#\s*Task result|Status:)/im.test(x.text.slice(0, 80)))
    // `claude agents` can keep saying working after a resumed turn has ended: when the
    // last thing written is the task result and the transcript has been quiet, it's idle.
    let state = String(e.state ?? '')
    if (!m) state = e.state === 'working' || e.status === 'busy' ? 'working' : 'idle'
    const lastText = [...rows].reverse().find(x => x.kind === 'text' || x.kind === 'tool')
    const quiet = Date.now() - (writtenAt.get(String(e.sessionId)) ?? Date.now()) > QUIET_MS
    if (state === 'working' && quiet && lastText?.kind === 'text' && /^(#\s*Task result|Status:)/im.test(lastText.text.slice(0, 80)))
      state = 'blocked'
    const helpers = await helpersOf($, String(e.sessionId), state === 'working')
    for (const h of helpers) {
      const of = [...given].reverse().find(x => x.at <= h.startedAt)?.taskId ?? named
      if (!of || of === taskId) continue
      h.taskId = of
      h.goal = proj ? await goalOf($, proj.path, of) : ''
    }
    const message = [...rows].reverse().find(x => x.kind === 'text')?.text ?? ''
    const isResult = /^(#\s*Task result|Status:)/im.test(message.slice(0, 80))
    const said = plain(firstSentence(prose(isResult ? block(message, 'Summary') : message)))
    const a: LiveAgent = {
      id: shortId,
      sessionId: String(e.sessionId),
      name: String(e.name || `session ${shortId}`),
      project,
      role: m ? 'lead' : 'session',
      helpers,
      taskId,
      level,
      ...(e.tool ? { tool: String(e.tool) } : {}),
      ...ran.get(String(e.sessionId)),
      state,
      startedAt: Number(e.startedAt) || 0,
      goal,
      last: state === 'working' ? doingOf(rows) : activityOf(rows),
      said,
      isCurrent,
      regStatus: m ? (rec?.status ?? proj?.status ?? '') : '',
      lastAt: writtenAt.get(String(e.sessionId)) ?? 0,
      resultStatus: res ? block(res.text, 'Status').toLowerCase() : '',
      resultSummary: res ? tidy(block(res.text, 'Summary')).slice(0, 700) : '',
      resultNext: res ? tidy(block(res.text, 'Next step')).slice(0, 300) : '',
      resultTs: res?.ts ?? '',
      turnAt: clockToday([...rows].reverse().find(x => x.kind === 'you')?.ts ?? ''),
    }
    // two other sessions can share a name, and both are open
    if (!m && byName.has(a.name)) a.name = `${a.name} ${shortId}`
    const prev = byName.get(a.name)
    if (!prev || a.startedAt > prev.startedAt) byName.set(a.name, a)
  }
  return [...byName.values()].sort(
    (a, b) => (a.state === 'working' ? 0 : 1) - (b.state === 'working' ? 0 : 1) || b.startedAt - a.startedAt,
  )
}

// ---- refreshing -----------------------------------------------------------------------

async function refreshBoard($: EngineInterface) {
  try {
    const b = await buildBoard($)
    await update($, board, () => b)
  } catch {}
  try {
    const l = await buildLists($)
    await update($, lists, () => l)
  } catch {}
}

function refreshAgents($: EngineInterface): Promise<void> {
  return (agentsRun ??= readAgents($).finally(() => {
    agentsRun = undefined
  }))
}

async function readAgents($: EngineInterface) {
  try {
    const b = await read($, board)
    const list = await listAgents($, b.projects)
    for (const a of list) {
      known.set(a.name, a)
      // only task sessions tell the owner anything: their own other sessions need no notice
      if (a.role !== 'lead') continue
      const before = prevState.get(a.name)
      if (before === 'working' && a.state !== 'working') {
        const msg = isWaiting(a) ? `▲ ${a.project} is waiting for you` : `✓ ${a.project}'s agent finished its turn`
        $.ui.toast(msg)
        void Promise.resolve($.ui.notify(msg, { title: 'unigent', key: a.name, untilBack: true })).catch(() => {})
      }
      prevState.set(a.name, a.state)
    }
    await update($, agents, () => list)
    const w = list.filter(a => a.role === 'lead' && a.state === 'working').length
    const q = list.filter(isWaiting).length
    $.ui.status(w + q > 0 ? `● ${w} running${q ? ` · ▲ ${q} waiting for you` : ''}` : undefined)
  } catch {}
}

async function refreshStreams($: EngineInterface) {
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
async function attachAgent($: EngineInterface, a: LiveAgent) {
  if (a.tool) {
    $.ui.toast(`opening a ${a.tool} session is not supported; answer it with: unigent reply ${a.project} "…"`)
    return
  }
  await update($, seen, m => ({ ...m, [a.project]: Date.now() }))
  if (selfBackground) {
    // shown in the agent view, the owner asked for a switch at once: no confirmation first,
    // and the steps to do it by hand only if the direct switch fails
    void openHere($, a)
    return
  }
  // the dashboard is hidden while the agent has the window, so say how to come back first
  await update($, draft, d => ({ ...d, '#open': a.name }))
}

/** Hand the window to the agent: at once in the background, else after the owner confirmed in the banner. */
async function openHere($: EngineInterface, a: LiveAgent) {
  if (a.tool) return attachAgent($, a)
  ring = '' // the button that had it goes with the banner
  await update($, draft, d => ({ ...d, '#open': '', '#switch': '' }))
  try {
    const r = await $.process.run(['claude', 'attach', a.id], { cwd: home || undefined, terminal: true })
    const left = r.exitCode === 0 || r.exitCode === 130
    // in the background a failed attach is only an exit code (its output went to the terminal)
    if (!left && selfBackground) await showSwitch($, a, `claude attach exited with ${r.exitCode}`)
    else $.ui.toast(left ? '← back in unigent' : `← back in unigent (the agent view closed with ${r.exitCode})`)
  } catch (err: any) {
    const why = String(err?.message ?? err)
    if (selfBackground) {
      await showSwitch($, a, why)
    } else if (/question|another program|turn/i.test(why)) {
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
async function showSwitch($: EngineInterface, a: LiveAgent, why = '') {
  const at = await selectionNow($)
  await update($, draft, d => ({ ...d, '#switch': a.name, '#switch-at': at, '#switch-turn': String(a.turnAt), '#switch-why': why }))
  void Promise.resolve($.ui.copy({ text: a.project })).catch(() => {})
  $.ui.toast(`← opens the agent list: pick ${a.project}'s agent · ← again and pick unigent to come back`)
}

async function openAgent($: EngineInterface, a: LiveAgent) {
  known.set(a.name, a)
  lastSeen.delete(a.name)
  await update($, seen, m => ({ ...m, [a.project]: Date.now() }))
  await update($, view, () => a.name)
  await openPane($, { id: PANE, columns: PANE_COLUMNS, title: `unigent · ${a.project}`, focus: true })
  void refreshStreams($)
}

export async function backToBoard($: EngineInterface) {
  ring = ''
  await update($, view, () => '')
  await openPane($, { id: PANE, columns: PANE_COLUMNS, title: 'unigent', focus: true })
}

// ---- talking to agents ------------------------------------------------------------------

type Delivery = { ok: boolean; how: string; why: string }

/** Answer a project's current session the unigent way (records, ledger, budget stay right). */
/** The session to name to unigent: only when the project has more than one open, else it needs none. */
async function namedSession($: EngineInterface, project: string, session?: string): Promise<string | undefined> {
  const p = (await read($, board)).projects.find(x => x.name === project)
  return p?.others?.length ? session : undefined
}

async function replyProject($: EngineInterface, project: string, text: string, sessionId?: string, session?: string): Promise<Delivery> {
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
    const named = await namedSession($, project, session)
    const r = await unigent($, ['reply', project, text, ...(named ? ['--session', named] : [])], 90000)
    if (r.exitCode === 0) return { ok: true, how: 'resumed', why: '' }
    if (r.exitCode === 3) {
      const live = parseLive(String(r.stdout ?? ''))
      const msg = live.message || `Reply from the owner (relayed by the orchestrator): ${text}`
      const ok =
        (live.to && (await deliver(live.to, msg))) || (sessionId ? await deliver({ sessionId }, msg) : false)
      if (ok) {
        await unigent($, ['reply', '--sent', project, ...(named ? [named] : [])], 60000)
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

async function sendToAgent($: EngineInterface, a: LiveAgent, text: string) {
  const t = text.trim()
  if (!t) return
  const stamp = Date.now()
  await update($, sent, m => ({
    ...m,
    [a.name]: [...(m[a.name] ?? []).filter(s => s.status !== 'failed'), { text: t, at: stamp, status: 'sending' as const }],
  }))

  let res: Delivery = { ok: false, how: '', why: '' }
  if (a.isCurrent) res = await replyProject($, a.project, t, a.sessionId, a.id)
  if (!res.ok && a.tool) res = { ok: false, how: '', why: res.why || `${a.tool} does not support live messaging` }
  else if (!res.ok) {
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

async function answerProject($: EngineInterface, p: Proj, text: string, ag?: LiveAgent) {
  const t = text.trim()
  if (!t) return
  $.ui.toast(`sending to ${p.name}…`)
  // with several open sessions the question is one session's: answer that one, not the one that speaks
  const named = await namedSession($, p.name, p.session)
  const to = named ? (await read($, agents)).find(a => a.project === p.name && a.id === named) : ag
  const res = await replyProject($, p.name, t, to?.sessionId, p.session)
  if (res.ok) {
    await update($, draft, d => ({ ...d, [`answer:${p.name}`]: '' }))
    $.ui.toast(`✓ answered ${p.name} (${res.how})`)
    await refreshBoard($)
    void refreshAgents($)
  } else {
    $.ui.toast(`✕ not sent to ${p.name}: ${friendly(res.why)}`)
  }
}

async function pauseProject($: EngineInterface, project: string, session?: string) {
  try {
    const named = await namedSession($, project, session)
    const r = await unigent($, ['pause', project, ...(named ? [named] : [])], 60000)
    $.ui.toast(r.exitCode === 0 ? `‖ ${project} paused (resume within the hour)` : `couldn't pause ${project}: ${friendly(flat(String(r.stderr || r.stdout)))}`)
  } catch (err: any) {
    $.ui.toast(`couldn't pause ${project}: ${friendly(String(err?.message ?? err))}`)
  }
  await refreshBoard($)
  void refreshAgents($)
}

// ---- closing sessions -------------------------------------------------------------------

/** Ask unigent what may be closed, for the project of the open detail. The rules live in close.sh only. */
async function refreshClosable($: EngineInterface) {
  try {
    const s = await snapshot($)
    if (!s.opened) return
    const d = detailOf(s.curTab, s.opened, s.data)
    const project = d.closeAll ?? d.closeOne?.project ?? d.closeTask?.project
    if (!project) return
    const r = await unigent($, ['close', project, '--list'], 60000)
    if (r.exitCode !== 0) return
    const found = parseClosable(String(r.stdout ?? ''))
    await update($, closable, m => ({ ...m, [project]: found }))
  } catch {}
}

/** x or f was pressed: ask first. `ones` are the sessions x is about; `finished` asks for every finished one. */
async function askClose($: EngineInterface, project: string, ones: LiveAgent[], finished: boolean) {
  const [live, answered] = await Promise.all([read($, agents), read($, closable)])
  const verdicts = answered[project] ?? {}
  const queue = finished
    ? finishedOf(live, project, verdicts, ones[0]?.id)
    : ones.filter(a => verdicts[a.id]?.ok).map(a => ({ id: a.id, label: labelOf(a, live) }))
  ring = ''
  if (queue.length) await update($, closing, () => ({ project, queue, total: queue.length, finished, busy: false }))
}

/** "close all agents of this task": show the task, ask unigent what may go, then ask for each session. */
async function closeTask($: EngineInterface, item: Item, index: number) {
  ring = ''
  await update($, closing, () => null)
  await loadTaskDoc($, item)
  await choose($, 'projects', item, index, true)
  await refreshClosable($)
  const { opened } = await snapshot($)
  if (opened?.id === item.id) await askClose($, item.project!.name, item.task!.sessions, false)
}

/** y or n for the session asked about; the next one, if any, is asked for after it. */
async function answerClose($: EngineInterface, yes: boolean) {
  const c = await read($, closing)
  if (!c || c.busy) return
  const [head, ...rest] = c.queue
  ring = ''
  if (yes) {
    // marked first, so a second y cannot answer for a session not yet asked about
    await update($, closing, () => ({ ...c, busy: true }))
    try {
      const args = ['close', c.project, head!.id, ...(c.finished ? ['--finished'] : [])]
      const r = await unigent($, args, 60000)
      const why = flat(String(r.stderr || r.stdout)).replace(/^unigent: /, '')
      // a session with no process left: unigent says so, and that is not an error
      const stale = /^already stopped \(stale entry\): .*$/m.exec(String(r.stdout ?? ''))?.[0]
      $.ui.toast(r.exitCode !== 0 ? friendly(why) : stale ? `■ ${stale}` : `■ closed ${head!.label}`)
    } catch (err: any) {
      $.ui.toast(`couldn't close ${head!.label}: ${friendly(String(err?.message ?? err))}`)
    }
  }
  // leaving the detail meanwhile withdrew the rest
  await update($, closing, now => (now && rest.length ? { ...c, queue: rest, busy: false } : null))
  if (!yes) return
  await agentsRun
  await refreshBoard($)
  await refreshAgents($)
  await refreshClosable($)
}

// ---- banners ----------------------------------------------------------------------------

const OPEN_HINT = 'Back to unigent: ← then Esc. Don\'t pick “unigent” in that list.'
const backgroundWhy = (why: string) => `Couldn't switch from here: ${clip(why, 80)}. Do it through the agent view:`
const switchHint = (project: string) => `Press ← in the chat, pick ${project} (name copied). ← again and pick unigent to return.`
/** the × of each banner: its key, which the focus ring reports */
const CLOSE_KEY = { '#open': 'open-cancel', '#switch': 'switch-ok' } as const

/** Close a banner; its button had the focus ring, and Enter must not keep pointing at it. */
export async function dismiss($: EngineInterface, banner: '#open' | '#switch') {
  ring = ''
  await update($, draft, d => ({ ...d, [banner]: '' }))
}

/** What the panel has selected: the peeked agent, the tab, the selected row and the open detail. */
async function selectionNow($: EngineInterface): Promise<string> {
  const [peeked, curTab, at] = await Promise.all([read($, view), read($, tab), read($, nav)])
  return JSON.stringify([peeked, curTab, at.sel[curTab as TabId]?.id ?? '', at.open?.id ?? ''])
}

/**
 * Take the switch banner down once it has served. Claude Code does not say which session the owner is
 * looking at, so two signs stand in: the panel's selection has moved off the agent, or the agent got a
 * message since (the owner reached it).
 */
async function retireSwitch($: EngineInterface) {
  try {
    const [drafts, live] = await Promise.all([read($, draft), read($, agents)])
    const name = drafts['#switch']
    if (!name) return
    const turn = live.find(x => x.name === name)?.turnAt ?? 0
    if (drafts['#switch-at'] === (await selectionNow($)) && turn <= Number(drafts['#switch-turn'])) return
    // the ring stays where the owner has it, unless it was on the × that goes
    if (ring === CLOSE_KEY['#switch']) ring = ''
    await update($, draft, d => ({ ...d, '#switch': '' }))
  } catch {}
}

/** A banner's text as the lines its box draws, so the rows counted are the rows drawn. */
function bannerText(banner: '#open' | '#switch', project: string, cols: number, why = ''): { head: string[]; body: string[] } {
  // two cells of border and two of padding; the heading also leaves room for " ×"
  const inner = cols - 4
  const title = banner === '#open' ? `Open ${project}'s chat in this window?` : `Switch the main window to ${project}`
  const paragraphs = banner === '#open' ? [OPEN_HINT] : [...(selfBackground && why ? [backgroundWhy(why)] : []), switchHint(project)]
  return { head: wrapLines(title, inner - 2), body: paragraphs.flatMap(p => wrapLines(p, inner)) }
}

/** A bordered notice with × at its top right; `actions` is the row of buttons under the text. */
function bannerBox($: EngineInterface, e: any, banner: '#open' | '#switch', project: string, cols: number, actions?: any, why?: string) {
  const { Box, Text, Button } = elements($, e)
  const { head, body } = bannerText(banner, project, cols, why)
  return (
    <Box key={`${banner.slice(1)}-banner`} flexDirection="column" borderStyle="round" borderColor="cyan" paddingX={1} marginBottom={1}>
      <Box>
        <Text bold>{fit(head[0] ?? '', cols - 5)}</Text>
        <Button key={CLOSE_KEY[banner]} plain onPress={() => dismiss($, banner)}>
          <Text color="cyan" bold>×</Text>
        </Button>
      </Box>
      {head.slice(1).map((l, i) => (
        <Text key={`h-${i}`} bold>
          {l}
        </Text>
      ))}
      {body.map((l, i) => (
        <Text key={`l-${i}`} dimColor>
          {l}
        </Text>
      ))}
      {actions}
    </Box>
  )
}

/** Before the agent takes the window: how to come back, and the button that opens it. */
function openBanner($: EngineInterface, e: any, drafts: Record<string, string>, live: LiveAgent[], cols: number) {
  const name = drafts['#open'] ?? ''
  if (!name) return null
  const { Box, Button } = $.ui.resolve(e)
  const a = live.find(x => x.name === name) ?? known.get(name)
  if (!a) return null
  return bannerBox(
    $,
    e,
    '#open',
    a.project,
    cols,
    <Box>
      <Button key="open-now" variant="primary" autoFocus onPress={() => {
          void openHere($, a)
        }}>
        Open
      </Button>
    </Box>,
  )
}

/** While the window cannot be handed over: how to switch it to the agent. */
function switchBanner($: EngineInterface, e: any, drafts: Record<string, string>, live: LiveAgent[], cols: number) {
  const name = drafts['#switch'] ?? ''
  if (!name) return null
  const a = live.find(x => x.name === name) ?? known.get(name)
  return a ? bannerBox($, e, '#switch', a.project, cols, undefined, drafts['#switch-why']) : null
}

/** The rows the banners take, so the list below them shrinks by as much; 0 when none shows. */
function bannerRows(drafts: Record<string, string>, live: LiveAgent[], cols: number): number {
  let rows = 0
  for (const banner of ['#open', '#switch'] as const) {
    const name = drafts[banner] ?? ''
    const a = name ? (live.find(x => x.name === name) ?? known.get(name)) : undefined
    if (!a) continue
    const { head, body } = bannerText(banner, a.project, cols, drafts['#switch-why'])
    // two borders and the blank row under the box; the open banner also has its button
    rows += head.length + body.length + 3 + (banner === '#open' ? 1 : 0)
  }
  return rows
}

// ---- the board's state, shared by the drawing and the keys ---------------------------------

async function snapshot($: EngineInterface) {
  const [b, live, drafts, seenAt, lst, saved, at, flags, docs] = await Promise.all([
    read($, board),
    read($, agents),
    read($, draft),
    read($, seen),
    read($, lists),
    read($, tab),
    read($, nav),
    read($, expanded),
    read($, taskdocs),
  ])
  // a tab saved by an earlier version may be gone
  const curTab: TabId = TABS.find(t => t.k === saved)?.k ?? 'projects'
  const data: Data = { board: b, agents: live, lists: lst, docs }
  const items = itemsOf(curTab, data, seenAt, flags)
  const chosen = indexOf(items, at.sel[curTab])
  // a detail whose row has gone falls back to the list
  const opened = at.open?.tab === curTab ? items.find(x => x.id === at.open!.id) : undefined
  return { data, drafts, curTab, items, chosen, opened }
}

async function choose($: EngineInterface, curTab: TabId, item: Item, index: number, open: boolean) {
  await update($, nav, n => ({
    sel: { ...n.sel, [curTab]: { id: item.id, index } },
    open: open ? { tab: curTab, id: item.id } : null,
  }))
}

/** "pause now?" and "Close …?" are questions about this moment: leaving the detail withdraws them. */
async function disarm($: EngineInterface) {
  await update($, closing, () => null)
  if ((await read($, expanded)).some(k => k.startsWith('pause?:')))
    await update($, expanded, l => l.filter(k => !k.startsWith('pause?:')))
}

/** Opening a finished project, its detail or its agents, is reading its result. */
async function markRead($: EngineInterface, item: Item) {
  if (item.kind !== 'review' || !item.project) return
  const name = item.project.name
  await update($, seen, m => ({ ...m, [name]: Date.now() }))
}

/** Show or hide what is under a project's or a task's row; the selection lands on that row. */
async function fold($: EngineInterface, curTab: TabId, item: Item, show: boolean) {
  const flags = item.task ? [`task+:${item.id}`, `task-:${item.id}`] : [`proj:${item.id}`]
  const set = item.task ? flags[show ? 0 : 1]! : show ? flags[0]! : ''
  await update($, expanded, l => [...l.filter(x => !flags.includes(x)), ...(set ? [set] : [])])
  const s = await snapshot($)
  const i = s.items.findIndex(x => x.id === item.id)
  if (i < 0) return
  await choose($, curTab, s.items[i]!, i, false)
  takeRing($, `row-${item.id}`)
  if (show && !item.task) await markRead($, s.items[i]!)
}

/** A press or Enter: a row with something under it folds it in or out, any other row opens its detail. */
async function openRow($: EngineInterface, curTab: TabId, item: Item, index: number) {
  if (item.expandable) return fold($, curTab, item, !item.open)
  await showDetail($, curTab, item, index)
}

/** Open a row's detail; a task row, which folds on Enter, gets here by `d` or its [details] marker. */
async function showDetail($: EngineInterface, curTab: TabId, item: Item, index: number) {
  ring = ''
  // a row that vanished on its own left its detail without withdrawing its question
  await update($, closing, () => null)
  await loadTaskDoc($, item)
  await choose($, curTab, item, index, true)
  await markRead($, item)
  void refreshClosable($)
}

async function closeDetail($: EngineInterface) {
  ring = ''
  await disarm($)
  await update($, nav, n => ({ ...n, open: null }))
}

/** Move the focus ring, when there is one, so that only one thing is highlighted and Enter means that. */
function takeRing($: EngineInterface, key: string) {
  if (!ring || ring === key) return
  ring = key
  // the engine waits for a row that the next drawing brings
  void Promise.resolve($.ui.focus({ requestId: PANE, key })).catch(() => {})
}

async function setTab($: EngineInterface, to: TabId) {
  // whatever had the ring, the new tab has it now: Enter must never press what the owner has left
  takeRing($, `tab-${to}`)
  await disarm($)
  await update($, tab, () => to)
  await update($, nav, n => ({ ...n, open: null }))
}

/** Move the selection to `to`; false when there is nowhere to go. */
async function moveTo($: EngineInterface, curTab: TabId, items: Item[], from: number, to: number): Promise<boolean> {
  const at = Math.max(0, Math.min(items.length - 1, to))
  if (at === from) return false
  const item = items[at]!
  await choose($, curTab, item, at, false)
  takeRing($, `row-${item.id}`)
  return true
}

// ---- keys --------------------------------------------------------------------------------

const KEYS = ['up', 'down', 'left', 'right', 'j', 'k', 'pageup', 'pagedown', 'home', 'end', 'return', 'escape', 'backspace', 'b', ...TABS.map(t => t.key)]

/** Whether the panel does something with this key. The engine waits, so it only reads and writes state. */
async function takeKey($: EngineInterface, e: any): Promise<boolean> {
  if (e.ctrl || e.meta) return false
  const key = String(e.key)
  const [drafts, live, peeked] = await Promise.all([read($, draft), read($, agents), read($, view)])
  // a banner waits for its own buttons; Esc closes it, and only the next Esc goes back
  if (bannerRows(drafts, live, 80) > 0) {
    if (key !== 'escape') return false
    ring = ''
    await update($, draft, d => ({ ...d, '#open': '', '#switch': '' }))
    return true
  }
  if (peeked) {
    if (key !== 'escape') return false
    ring = ''
    await update($, view, () => '')
    void openPane($, { id: PANE, columns: PANE_COLUMNS, title: 'unigent', focus: true }).catch(() => {})
    return true
  }
  const s = await snapshot($)
  if (s.data.board.noHome) return false
  const detail = s.opened ? detailOf(s.curTab, s.opened, s.data) : undefined
  // while the answer field has the ring, every letter and Enter are the owner's text
  if (key !== 'escape' && detail?.ask && ring === `ans-${detail.project!.name}`) return false

  const to = TABS.find(t => t.key === key)
  if (to) {
    if (to.k === s.curTab && !s.opened) return false
    await setTab($, to.k)
    return true
  }
  if (s.opened) {
    if (key === 'return' && !ring && detail?.ask) {
      ring = `ans-${detail.project!.name}`
      void Promise.resolve($.ui.focus({ requestId: PANE, key: ring })).catch(() => {})
      return true
    }
    if (key !== 'escape' && key !== 'backspace' && key !== 'b') return false
    await closeDetail($)
    return true
  }
  if (s.chosen < 0) return false
  if (key === 'right' || key === 'left') {
    const item = s.items[s.chosen]!
    if (key === 'right') {
      if (!item.expandable || item.open) return false
      await fold($, s.curTab, item, true)
      return true
    }
    // an open row closes; anything else closes the row it sits under
    const target = item.open ? item : s.items.find(x => x.id === item.parent)
    if (!target) return false
    await fold($, s.curTab, target, false)
    return true
  }
  if (key === 'return') {
    // on any other button (the clock, cleanup, another tab) Enter presses that button
    if (ring && !ring.startsWith('row-') && ring !== `tab-${s.curTab}`) return false
    await openRow($, s.curTab, s.items[s.chosen]!, s.chosen)
    return true
  }
  const step: Record<string, number> = {
    up: -1,
    k: -1,
    down: 1,
    j: 1,
    pageup: -pageRows,
    pagedown: pageRows,
    home: -s.items.length,
    end: s.items.length,
  }
  return step[key] === undefined ? false : moveTo($, s.curTab, s.items, s.chosen, s.chosen + step[key]!)
}

/** The wheel moves the selection while a list shows. */
async function takeScroll($: EngineInterface, e: any): Promise<boolean> {
  if (e.origin?.kind !== 'person' || !e.by) return false
  if (await read($, view)) return false
  const s = await snapshot($)
  if (s.opened || s.data.board.noHome || s.chosen < 0 || bannerRows(s.drafts, s.data.agents, 80) > 0) return false
  return moveTo($, s.curTab, s.items, s.chosen, s.chosen + e.by)
}

// ---- the board ---------------------------------------------------------------------------

async function renderBoard($: EngineInterface, e: any) {
  const { Box, Text, Button, Input, Markdown } = elements($, e)
  // VS Code scrolls the whole pane, so nothing there is cut to a height, filled or paged
  const web = e.surface === 'vscode'
  // one cell of padding on each side: everything below lays out in the inner width
  const cols: number = Math.max(28, (e.props?.bodyColumns ?? 70) - 2)
  const bodyRows: number = web ? 10000 : e.props?.scroll?.bodyRows || 24
  const inline = web || e.props?.placement === 'inline'
  const s = await snapshot($)
  const { data, drafts, curTab, items, chosen, opened } = s
  const b = data.board
  if (b.noHome) {
    if (e.surface === 'terminal') titleDrawn = false
    return <Text wrap="wrap">{NO_HOME}</Text>
  }
  const open = await read($, expanded)
  const isOpen = (k: string) => open.includes(k)
  const flag = async (key: string) => {
    await update($, expanded, list => (list.includes(key) ? list.filter(x => x !== key) : [...list, key]))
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

  // blank rows above and below are the first thing a short pane gives up
  let pad = bodyRows >= 16 ? 1 : 0
  let compact = cols < 42 || bodyRows < 8
  const banner = bannerRows(drafts, data.agents, cols)
  const takenRows = () => pad * 3 + (compact ? 1 : 2) + banner
  const confirming = await read($, closing)
  const verdicts = await read($, closable)
  const plan = opened ? planDetail() : undefined
  const taken = takenRows()
  /**
   * What the open detail draws, and in how many rows. The options, the answer field and the actions are
   * never cut, so a short pane gives up the air first, then the big title, then the options' second lines.
   */
  function planDetail() {
    const d = detailOf(curTab, opened!, data)
    const moreKey = `more:${curTab}:${opened!.id}`
    const expandedMore = isOpen(moreKey)
    const asking = isOpen(`pause?:${d.title}`)
    const project = d.closeAll ?? d.closeOne?.project ?? d.closeTask?.project
    const closes = closeLines(d, data.agents, project ? verdicts[project] : undefined, confirming, cols - 2)
    // while a close waits for its answer, that is the only thing to press
    const wanted = (confirming ? [] : d.actions).map(a => ({
      a,
      key: a === 'chat' ? 'o' : a === 'peek' ? 'v' : 's',
      text: a === 'pause' && asking ? 'pause now?' : a,
    }))
    // the engine draws "o: chat": the hotkey costs three cells
    const actionRows: (typeof wanted)[] = []
    let used = cols
    for (const x of wanted) {
      const w = x.text.length + 3
      if (used + 3 + w > cols - 2) {
        actionRows.push([x])
        used = w
      } else {
        actionRows[actionRows.length - 1]!.push(x)
        used += 3 + w
      }
    }
    const ask = d.ask
    for (let step = 0; ; step++) {
      if (step >= 1) pad = 0
      if (step >= 2) compact = true
      const airy = step < 3
      const optionLines = (ask?.options ?? []).map(o => ({
        letter: o.letter,
        lines: airy ? wrapLines(o.label || o.letter, cols - 5) : [cutCell(o.label || o.letter, cols - 5)],
      }))
      const askRows = ask
        ? optionLines.reduce((n, o) => n + o.lines.length, 0) + (airy && optionLines.length ? 1 : 0) + 1 + (ask.approval ? 1 : 0)
        : 0
      // the back line, the footer, the tabs and the blank row under the back line
      const space = bodyRows - takenRows() - (airy ? 4 : 3)
      // in the shortest pane the reasons give way; buttons and the confirm prompt never do
      const fitted = step < 3 || confirming ? closes : closes.filter(c => c.t !== 'note')
      const acts = actionRows.length + fitted.length
      const actions = acts ? acts + (airy ? 1 : 0) : 0
      const text = layoutDetail(d.parts, cols, space, { ask: askRows, actions }, expandedMore)
      if (text.rows > space && step === 3 && banner > 0)
        // a banner waits for its own answer: the detail's body comes back when it closes
        return { d, ag: d.agent, moreKey, expandedMore, asking, actionRows: [], closes: fitted.filter(c => c.t !== 'note'), ask, optionLines, askRows, space, airy, lines: [], more: false, gap: false, rows: 0 }
      if (text.rows <= space || step === 3)
        return { d, ag: d.agent, moreKey, expandedMore, asking, actionRows, closes: fitted, ask, optionLines, askRows, space, airy, ...text }
    }
  }

  const blank = (key: string) => <Text key={key}> </Text>
  /** the gap that pushes what follows to the right edge */
  const spring = () => <Box key="spring" flexGrow={1} />
  const blanks = (key: string, n: number) => Array.from({ length: Math.max(0, n) }, (_, i) => blank(`${key}-${i}`))

  // ---- title
  const clock = b.at || '…'
  const waiting = grouped(data).needs.length
  const refresh = (
    <Button key="refresh" plain onPress={() => {
        void runRefresh()
      }}>
      <Text dimColor>{clock}</Text>
    </Button>
  )
  const coloured = (word: string, row: number) =>
    [...word].map((ch, i) => (
      <Text key={`t${row}-${i}`} bold color={ch === ' ' ? undefined : titleColour(i, word.length)}>
        {ch}
      </Text>
    ))
  // the waiting count goes first when the line is full, then the version
  const room = compact ? cols - 7 - clock.length - 1 : cols - BANNER_W
  let ver = b.version ? (compact ? ` v${b.version}` : `  v${b.version}`) : ''
  let count = waiting > 0 ? `  ▲ ${waiting}` : ''
  if (ver.length + count.length > room) count = ''
  if (ver.length > room) ver = ''
  let still = ''
  try {
    still = (await $.env.get('UNIGENT_TITLE_ANIMATE')) || ''
  } catch {}
  // only the terminal can repaint cells in place; elsewhere the colours stay put
  const moving = e.surface === 'terminal' && !compact && !/^(0|off|false)$/i.test(still)
  if (e.surface === 'terminal') {
    titleDrawn = moving
    if (moving) startTitle($)
    else stopTitle()
  }
  const bannerRow = (row: number) => {
    if (!moving) return coloured(BANNER[row]!, row)
    const { Raster } = $.ui.resolve(e)
    return <Raster key={BANNER_KEYS[row]!} columns={BANNER_W} rows={1} cells={titleCells(BANNER[row]!, titleStep)} />
  }
  const webTitle = () => (
    <Box flexWrap="nowrap" alignItems="center" columnGap={2}>
      <Box flexShrink={0}>
        <Markdown key="title" text="## unigent" />
      </Box>
      {b.version ? <Text dimColor>{`v${b.version}`}</Text> : null}
      {waiting > 0 ? (
        <Text color="yellow" bold>{`▲ ${waiting} waiting`}</Text>
      ) : null}
      {spring()}
      {refresh}
    </Box>
  )
  const title = web ? (
    webTitle()
  ) : compact ? (
    <Box>
      {coloured('UNIGENT', 0)}
      <Text dimColor>{ver}</Text>
      <Text color="yellow">{count}</Text>
      <Text>{' '.repeat(Math.max(1, cols - 7 - ver.length - count.length - clock.length))}</Text>
      {refresh}
    </Box>
  ) : (
    <Box flexDirection="column">
      <Box>
        {bannerRow(0)}
        <Text>{' '.repeat(Math.max(1, cols - BANNER_W - clock.length))}</Text>
        {refresh}
      </Box>
      <Box>
        {bannerRow(1)}
        <Text dimColor>{ver}</Text>
        <Text color="yellow">{count}</Text>
      </Box>
    </Box>
  )

  // ---- tabs, always the last row
  const labels = cols >= 40 ? 'long' : 'short'
  const tabRow = (
    <Box gap={labels === 'long' ? 1 : 0}>
      {TABS.map(t => {
        const on = t.k === curTab
        const label = on ? `[${t[labels]}]` : ` ${t[labels]} `
        const at = label.toLowerCase().indexOf(t.key)
        const look = on
          ? { color: HIGHLIGHT.colours['cyan'], backgroundColor: HIGHLIGHT.bg, bold: true }
          : { dimColor: true }
        return (
          <Button key={`tab-${t.k}`} plain onPress={() => setTab($, t.k)}>
            <Text key="a" {...look}>{label.slice(0, at)}</Text>
            <Text key="b" {...look} underline>{label.slice(at, at + 1)}</Text>
            <Text key="c" {...look}>{label.slice(at + 1)}</Text>
          </Button>
        )
      })}
    </Box>
  )
  // the tab shown is the one filled button; the others are links beside it
  const webTabs = () => (
    <Box key="tabs" flexWrap="wrap" alignItems="center" columnGap={2} marginBottom={1}>
      {TABS.map(t => {
        if (t.k !== curTab)
          return (
            <Button key={`tab-${t.k}`} plain onPress={() => setTab($, t.k)}>
              <Text dimColor>{t.long}</Text>
            </Button>
          )
        const Raw = $.ui.resolve(e).Button
        return (
          <Raw key={`tab-${t.k}`} variant="primary" onPress={() => setTab($, t.k)}>
            {t.long}
          </Raw>
        )
      })}
    </Box>
  )
  const frame = (body: any) => (
    <Box flexDirection="column">
      <Box flexDirection="column" marginLeft={1} marginTop={pad} marginBottom={pad}>
        {openBanner($, e, drafts, data.agents, cols)}
        {switchBanner($, e, drafts, data.agents, cols)}
        <Box flexDirection="column" marginBottom={pad}>
          {title}
        </Box>
        {web && webTabs()}
        {body}
        {!web && tabRow}
      </Box>
    </Box>
  )
  const dashes = (n: number) => (
    <Text key="dashes" color="gray">
      {'─'.repeat(Math.max(0, n))}
    </Text>
  )

  // ---- one row's detail
  if (opened) {
    const { d, ag, moreKey, expandedMore, asking, actionRows, closes, ask, optionLines, askRows, space, lines, more, gap, airy } = plan!

    const askBlock = () => {
      const p = d.project!
      const dkey = `answer:${p.name}`
      const field = `ans-${p.name}`
      return (
        <Box key="ask" flexDirection="column">
          {optionLines.map(o => (
            <Box key={`opt-${o.letter}`} marginLeft={2}>
              <Button
                key={`optb-${p.name}-${o.letter}`}
                plain
                onPress={async () => {
                  await update($, draft, x => ({ ...x, [dkey]: o.letter }))
                  ring = field
                  void Promise.resolve($.ui.focus({ requestId: PANE, key: field })).catch(() => {})
                }}
              >
                <Text color="cyan" bold>
                  {o.letter}
                </Text>
              </Button>
              <Box flexDirection="column" width={cols - 3}>
                {o.lines.map((l, i) => (
                  <Text key={`ol-${i}`}>{`  ${l}`}</Text>
                ))}
              </Box>
            </Box>
          ))}
          {airy && optionLines.length > 0 && blank('ask-gap')}
          <Box marginLeft={2}>
            <Input
              key={field}
              placeholder={ask!.options.length && cols >= 42 ? '› Enter to type, or click a letter…' : '› Enter to type…'}
              value={drafts[dkey] ?? ''}
              onInput={(v: string) => {
                ring = field
                void update($, draft, x => ({ ...x, [dkey]: v }))
              }}
              onSubmit={(v: string) => {
                void answerProject($, p, v, ag)
              }}
            />
          </Box>
          {ask!.approval && (
            <Box marginLeft={2}>
              <Button
                key={`approve-${p.name}`}
                plain
                hotkey="c"
                onPress={async (press: any) => {
                  await $.ui.copy({ text: `unigent approve ${p.name} "what you approve"`, surface: press?.surface })
                  $.ui.toast('copied')
                }}
              >
                <Text dimColor>copy approval command</Text>
              </Button>
            </Box>
          )}
        </Box>
      )
    }

    const status = clip(d.status.text, cols - 12)
    const nameRoom = cols - [...status].length - 1
    const name = clip(`← ${d.title}`, nameRoom)
    let height = 0
    const content = lines.map((l, i) => {
      height += l.t === 'ask' ? askRows : 1
      if (l.t === 'ask') return askBlock()
      if (l.t === 'blank') return blank(`d-${i}`)
      if (l.t === 'head')
        return (
          <Text key={`d-${i}`} dimColor>
            {l.text}
          </Text>
        )
      if (l.t === 'text')
        return (
          <Box key={`d-${i}`} marginLeft={2}>
            <Text>{l.text}</Text>
          </Box>
        )
      return (
        <Box key={`d-${i}`}>
          {web ? (
            <Box width={LABEL_W} flexShrink={0}>
              <Text dimColor>{l.label}</Text>
            </Box>
          ) : (
            <Text dimColor>{fit(l.label, LABEL_W)}</Text>
          )}
          <Box marginLeft={2} width={cols - LABEL_W - 2}>
            <Text color={l.color}>{l.value}</Text>
          </Box>
        </Box>
      )
    })
    const acts = actionRows.length + closes.length
    height += (more ? 1 : 0) + (gap ? 1 : 0) + (acts ? acts + (airy ? 1 : 0) : 0)

    return frame(
      <Box flexDirection="column">
        <Box>
          <Button key="back-list" plain onPress={() => closeDetail($)}>
            <Text bold>{name}</Text>
          </Button>
          {web ? spring() : <Text>{' '.repeat(Math.max(1, cols - [...name].length - [...status].length))}</Text>}
          <Text color={d.status.color}>{status}</Text>
        </Box>
        {airy && blank('head-gap')}
        {content}
        {gap && blank('more-gap')}
        {more && (
          <Button key="more" plain onPress={() => flag(moreKey)}>
            <Text dimColor>{expandedMore ? 'less' : 'more ▸'}</Text>
          </Button>
        )}
        {airy && acts > 0 && blank('act-gap')}
        {actionRows.map((r, i) => (
          <Box key={`acts-${i}`} marginLeft={2} gap={3}>
            {r.map(x => (
              <Button
                key={`${x.a}-${d.title}`}
                plain
                hotkey={x.key}
                onPress={async () => {
                  if (x.a === 'chat') return void attachAgent($, ag!)
                  if (x.a === 'peek') return openAgent($, ag!)
                  await flag(`pause?:${d.title}`)
                  if (asking) void pauseProject($, d.title, d.agent?.id)
                }}
              >
                <Text color={x.a !== 'pause' ? 'cyan' : asking ? 'yellow' : undefined}>{x.text}</Text>
              </Button>
            ))}
          </Box>
        ))}
        {closes.map((c, i) => (
          <Box key={`close-${i}`} marginLeft={2} gap={3}>
            {c.t === 'note' && <Text dimColor>{c.text}</Text>}
            {c.t === 'prompt' && (
              <Text color="yellow" bold>
                {c.text}
              </Text>
            )}
            {c.t === 'button' && (
              <Button
                key={`close-${c.key}-${d.title}`}
                plain
                hotkey={c.key}
                onPress={() =>
                  askClose(
                    $,
                    d.closeTask?.project ?? d.closeAll ?? d.closeOne!.project,
                    d.closeTask?.sessions ?? (d.closeOne ? [d.closeOne] : []),
                    c.key === 'f',
                  )
                }
              >
                <Text color="cyan">{c.text}</Text>
              </Button>
            )}
            {c.t === 'answer' && (
              <Button key={`yes-${c.id}`} plain hotkey="y" onPress={() => answerClose($, true)}>
                <Text color="yellow">yes, close</Text>
              </Button>
            )}
            {c.t === 'answer' && (
              <Button key={`no-${c.id}`} plain hotkey="n" onPress={() => answerClose($, false)}>
                <Text>no, keep</Text>
              </Button>
            )}
          </Box>
        ))}
        {!inline && blanks('fill', space - height)}
        {!web && (
          <Box>
            <Text color="gray">── </Text>
            <Text dimColor>esc back</Text>
            <Text> </Text>
            {dashes(cols - 12)}
          </Box>
        )}
      </Box>,
    )
  }

  // ---- a list
  const W = cols
  const longest = Math.max(0, ...items.map(x => [...(x.cells['name'] ?? x.cells['project'])!.text].length + treeOf(x, W).length - 1))
  const toolled = curTab === 'projects' || curTab === 'questions'
  const longestTool = toolled ? Math.min(20, Math.max(0, ...items.map(x => [...(x.cells['tool']?.text ?? '')].length))) : 0
  const columns = columnsOf(curTab, W, longest, items.some(x => x.depth), longestTool)
  const header = bodyRows >= 5
  // how many projects run on each tool, wrapped whole entries to the width; a short pane does without
  const toolLines: ReturnType<typeof toolCounts>[] = []
  if (toolled && items.length && bodyRows >= 7) {
    let used = W
    for (const t of toolCounts(b.projects)) {
      const n = [...`${t.mark} ${t.name} ${t.n}`].length
      if (used + 3 + n > W - 2) {
        toolLines.push([t])
        used = n
      } else {
        toolLines[toolLines.length - 1]!.push(t)
        used += 3 + n
      }
    }
  }
  const toolHead = (indent: number) =>
    toolLines.map((line, i) => (
      <Box key={`tools-${i}`} paddingLeft={indent}>
        {line.map((t, j) => (
          <Text key={t.name}>
            {j ? <Text dimColor>{' · '}</Text> : null}
            <Text color={t.color}>{`${t.mark} `}</Text>
            <Text dimColor>{`${t.name} ${t.n}`}</Text>
          </Text>
        ))}
      </Box>
    ))
  const rows = Math.max(1, bodyRows - taken - (header ? 1 : 0) - toolLines.length - 2)
  pageRows = rows
  // the window moves only when the selection would leave it
  let top = Math.min(tops.get(curTab) ?? 0, Math.max(0, chosen))
  top = Math.max(top, chosen - rows + 1)
  top = Math.max(0, Math.min(top, items.length - rows))
  tops.set(curTab, top)
  const shown = items.slice(top, top + rows)

  const cellText = (text: string, c: Col, tail = '', words = false, brief = '') => {
    if (tail) {
      if (brief && [...tail].length > c.width) return fit(brief, c.width)
      const room = c.width - [...tail].length
      return fit(room >= 6 || !text ? cutCell(text, Math.max(0, room)) + tail : tail.replace(/^ · /, ''), c.width)
    }
    if (!c.right) return fit(words ? wordClip(text, c.width) : text, c.width)
    return fitLeft(cutCell(text, c.width), c.width)
  }
  const row = (item: Item, index: number) => {
    const selected = index === chosen
    const bg = selected ? HIGHLIGHT.bg : undefined
    const dim = !selected && !!item.dim
    // on the highlight every text gets a colour of its own: the theme's default may not show on it
    const tint = (colour: string | undefined) =>
      selected ? (HIGHLIGHT.colours[colour ?? ''] ?? HIGHLIGHT.text) : colour
    const tree = treeOf(item, W)
    return (
      <Box key={`r-${item.id}`} width={W} backgroundColor={bg}>
        <Button key={`row-${item.id}`} plain onPress={() => openRow($, curTab, item, index)}>
          <Text key="bar" color={tint('cyan')} backgroundColor={bg}>
            {selected ? '▌' : ' '}
          </Text>
          <Text key="tree" color={tint('gray')} backgroundColor={bg} dimColor={!selected}>
            {tree}
          </Text>
          <Text key="mark" color={tint(item.color)} backgroundColor={bg}>{`${item.mark} `}</Text>
          {columns.map((c, i) => {
            const cell = c.key === 'count' && W < 60 && item.narrowCount ? { text: item.narrowCount } : item.cells[c.key]
            const first = c.key === 'name' || c.key === 'project'
            const width = i ? c.width : c.width - (tree.length - 1)
            return (
              <Text
                key={c.key}
                color={tint(cell?.color)}
                backgroundColor={bg}
                bold={first && (selected || !!item.bold)}
                dimColor={dim}
              >
                {(i ? '  ' : '') + cellText(cell?.text ?? '', { ...c, width }, cell?.tail, item.words, cell?.brief)}
              </Text>
            )
          })}
        </Button>
      </Box>
    )
  }

  // ---- the list in VS Code: every column a Box of its own width, the last text column taking the rest
  const flex = [...columns].reverse().find(c => !['age', 'lv', 'level', 'state', 'tool', 'toolMark'].includes(c.key))?.key
  const webWidth = (c: Col) => c.width + (c.key === 'state' ? 2 : c.key === 'age' || c.key === 'tool' ? 1 : 0)
  const webCell = (c: Col, child: any, indent = 0) =>
    c.key === flex && c !== columns[0] ? (
      <Box key={c.key} flexGrow={1} flexShrink={1} minWidth={0} overflow="hidden">
        {child}
      </Box>
    ) : (
      <Box
        key={c.key}
        width={Math.max(c.key === 'toolMark' ? 2 : 4, webWidth(c) - indent)}
        flexShrink={0}
        overflow="hidden"
        justifyContent={c.right ? 'flex-end' : undefined}
      >
        {child}
      </Box>
    )
  const webHeader = () => (
    <Box key="header" flexWrap="nowrap" columnGap={1} paddingX={1}>
      <Box key="mark" width={2} flexShrink={0} />
      {columns.map(c => webCell(c, <Text dimColor>{c.head}</Text>))}
    </Box>
  )
  const webRow = (item: Item, index: number) => {
    const indent = (item.depth ?? 0) * 2
    return (
      <Box
        key={`r-${item.id}`}
        flexWrap="nowrap"
        alignItems="center"
        columnGap={1}
        paddingX={1}
        backgroundColor={index === chosen ? 'userMessageBackground' : undefined}
      >
        <Box key="mark" width={2} flexShrink={0} marginLeft={indent}>
          <Text color={item.color}>{item.mark}</Text>
        </Box>
        {columns.map((c, i) => {
          const cell = c.key === 'count' && W < 60 && item.narrowCount ? { text: item.narrowCount } : item.cells[c.key]
          const tail = cell?.brief && [...(cell.tail ?? '')].length > c.width ? cell.brief : (cell?.tail ?? '')
          const text = (cell?.text ?? '') + tail
          if (i === 0)
            return webCell(
              c,
              <Button key={`row-${item.id}`} plain onPress={() => openRow($, curTab, item, index)}>
                <Text bold={!!item.bold} dimColor={!!item.dim}>
                  {cutCell(text, Math.max(4, c.width - indent))}
                </Text>
              </Button>,
              indent,
            )
          return webCell(
            c,
            <Text color={cell?.color} dimColor={!!item.dim} wrap="truncate-end">
              {text}
            </Text>,
          )
        })}
      </Box>
    )
  }
  const webFooter = () => {
    if (curTab !== 'projects') return null
    const at = items[chosen]
    return (
      <Box key="footer" flexWrap="wrap" alignItems="center" columnGap={2} marginTop={1} paddingX={1}>
        <Text dimColor>{`${b.today} today${b.queued ? ` · ${b.queued} queued` : ''}`}</Text>
        <Button key="cleanup" plain onPress={() => {
            void runCleanup()
          }}>
          <Text>cleanup</Text>
        </Button>
        {spring()}
        {at?.task?.taskId ? (
          <Button key={`details-${at.id}`} plain hotkey="d" onPress={() => showDetail($, curTab, at, chosen)}>
            details
          </Button>
        ) : null}
        {at?.task?.sessions.length ? (
          <Button key="close-task" plain hotkey="x" onPress={() => closeTask($, at, chosen)}>
            close task
          </Button>
        ) : null}
      </Box>
    )
  }

  const tabInfo = TABS.find(t => t.k === curTab)!
  const emptyText = b.at ? tabInfo.empty : 'loading…'
  const position = items.length ? `${top + 1}-${top + shown.length} of ${items.length}` : ''
  const footer = () => {
    const wide = W >= 60
    const tail = position ? ` ${position}` : ''
    if (curTab !== 'projects') {
      const end = wide && position ? ' ──' : ''
      return (
        <Box>
          {dashes(W - tail.length - end.length)}
          <Text dimColor>{tail}</Text>
          <Text color="gray">{end}</Text>
        </Box>
      )
    }
    const lead = wide ? '── ' : ''
    const end = wide && position ? ' ──' : ''
    const at = items[chosen]
    if (at?.task?.taskId || at?.task?.sessions.length) {
      const details = !!at.task.taskId
      const closable = at.task.sessions.length > 0
      // "d: [details]" and the space after it
      const marker = details ? 13 : 0
      const full = 'close all agents of this task'
      const fits = wide && lead.length + marker + full.length + 4 + tail.length + end.length <= W
      const label = closable ? (fits ? full : 'close task') : ''
      const used = lead.length + marker + (label ? label.length + 4 : 0) + tail.length + end.length
      return (
        <Box>
          <Text color="gray">{lead}</Text>
          {details && (
            <Button key={`details-${at.id}`} plain hotkey="d" onPress={() => showDetail($, curTab, at, chosen)}>
              <Text color="cyan">[details]</Text>
            </Button>
          )}
          {details && <Text> </Text>}
          {closable && (
            <Button key="close-task" plain hotkey="x" onPress={() => closeTask($, at, chosen)}>
              <Text color="cyan">{label}</Text>
            </Button>
          )}
          {closable && <Text> </Text>}
          {dashes(W - used)}
          <Text dimColor>{tail}</Text>
          <Text color="gray">{end}</Text>
        </Box>
      )
    }
    let counts = `${b.today} today · ${b.queued ? `${b.queued} queued · ` : ''}`
    const width = () => lead.length + counts.length + 'cleanup'.length + 1 + tail.length + end.length
    if (width() >= W) counts = ''
    return (
      <Box>
        <Text color="gray">{lead}</Text>
        <Text dimColor>{counts}</Text>
        <Button key="cleanup" plain onPress={() => {
            void runCleanup()
          }}>
          <Text dimColor underline>
            cleanup
          </Text>
        </Button>
        <Text> </Text>
        {dashes(W - width())}
        <Text dimColor>{tail}</Text>
        <Text color="gray">{end}</Text>
      </Box>
    )
  }

  if (web)
    return frame(
      <Box flexDirection="column">
        {toolHead(1)}
        {items.length > 0 && webHeader()}
        {items.length === 0 ? (
          <Box paddingX={1}>
            <Text dimColor>{emptyText}</Text>
          </Box>
        ) : (
          shown.map((item, i) => webRow(item, top + i))
        )}
        {webFooter()}
      </Box>,
    )

  return frame(
    <Box flexDirection="column">
      {toolHead(2)}
      {header && items.length > 0 && (
        <Text dimColor>
          {' '.repeat(PREFIX) + columns.map(c => cellText(c.head, c)).join('  ')}
        </Text>
      )}
      {header && items.length === 0 && blank('no-header')}
      {items.length === 0 ? (
        <Box marginLeft={2}>
          <Text dimColor>{clip(emptyText, W - 2)}</Text>
        </Box>
      ) : (
        shown.map((item, i) => row(item, top + i))
      )}
      {!inline && blanks('pad', rows - Math.max(1, shown.length))}
      {footer()}
    </Box>,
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

async function renderAgent($: EngineInterface, e: any, name: string) {
  const { Box, Text, Button, Input, Markdown, Progress } = elements($, e)
  const web = e.surface === 'vscode'
  const cols: number = Math.max(30, e.props?.bodyColumns ?? 70)
  const narrow = cols < 60
  if (e.surface === 'terminal') {
    titleDrawn = false
    stopTitle()
  }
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
    const room = W - (ts ? ts.length + 1 : 0)
    const words = typeof text === 'string' ? (web ? cutCell(text, room) : fit(text, room)) + (ts ? ' ' + ts : '') : text
    const content = (
      <Text color={opts.color} dimColor={opts.dim} wrap="truncate-end">
        {words}
      </Text>
    )
    return (
      <Box key={key} {...(web ? { flexWrap: 'nowrap' as const, columnGap: 1 } : {})}>
        {web ? (
          <Box width={TAG} flexShrink={0}>
            <Text color={opts.color} dimColor={opts.dim ?? !opts.color}>
              {tag}
            </Text>
          </Box>
        ) : (
          <Text color={opts.color} dimColor={opts.dim ?? !opts.color}>
            {fit(tag, TAG)}
          </Text>
        )}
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
      {openBanner($, e, drafts, list, cols)}
      {switchBanner($, e, drafts, list, cols)}
      <Box>
        <Button key="back" plain hotkey={web ? undefined : 'b'} onPress={() => backToBoard($)}>
          <Text bold>{web ? `← ${a.project}` : fit(`← ${a.project}`, cols - (narrow ? 12 : 18) - 3)}</Text>
        </Button>
        {web && <Box flexGrow={1} />}
        <Text color={working ? 'green' : waiting ? 'yellow' : undefined} dimColor={!working && !waiting}>
          {web ? `${stateWord} ${stateAge}` : fitLeft(`${stateWord} ${stateAge}`, narrow ? 12 : 18)}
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
                if (pauseAsk) void pauseProject($, a.project, a.id)
              }}
            >
              <Text color={pauseAsk ? 'yellow' : undefined} dimColor={!pauseAsk}>
                {pauseAsk ? 'pause now?' : 'pause'}
              </Text>
            </Button>
          )}
          {!web && !narrow && <Text dimColor>(opens it here · come back with ← then Esc)</Text>}
        </Box>
      </Box>
    </Box>
  )
}

// ---- another plugin in the panel's place ------------------------------------------------------

/** Plugins already named in a warning: one line each, per load. */
const warned = new Set<string>()

/** Say once, in the transcript and a toast, that another plugin is in the way, where it is and how to remove it. */
async function warnClash($: EngineInterface, name: string, why: string) {
  if (warned.has(name)) return
  warned.add(name)
  let found: { id?: string; scope?: string; installPath?: string } | undefined
  try {
    const r = await $.process.run(['claude', 'plugin', 'list', '--json'], { timeoutMs: 15000 })
    found = (JSON.parse(r.stdout) as any[]).find(p => p.enabled && String(p.id).split('@')[0] === name)
  } catch {}
  const where = found?.installPath ?? 'path unknown'
  const fix = !found
    ? 'remove its --plugin-dir flag or CLAUDE_CODE_PLUGIN_DIRS entry (see claude plugin list)'
    : found.scope === 'session'
      ? 'remove that folder from CLAUDE_CODE_PLUGIN_DIRS in ~/.claude/settings.json (or drop --plugin-dir)'
      : `run claude plugin uninstall ${found.id}`
  const line = `unigent: panel clash with plugin "${name}" (${where}): ${why}. To remove it, ${fix}, then restart the session.`
  $.ui.log(line)
  $.ui.toast(line)
}

/** Open the panel; if another plugin holds its pane id, say so instead of failing silently. */
async function openPane($: EngineInterface, pane: Parameters<EngineInterface['ui']['open']>[0]) {
  try {
    await $.ui.open(pane)
    return true
  } catch (err: any) {
    const holder = /is held by (.+?): /.exec(String(err?.message ?? err))?.[1]
    if (!holder) throw err
    await warnClash($, holder, `it holds the pane "${pane.id}", so the unigent panel cannot open`)
    return false
  }
}

/** Register a command; a plugin that took the name first is named, and the session start goes on. */
async function registerCommand($: EngineInterface, spec: Parameters<EngineInterface['command']['register']>[0]) {
  try {
    await $.command.register(spec)
  } catch (err: any) {
    const holder = /the plugin (.+?) registered it already/.exec(String(err?.message ?? err))?.[1]
    if (!holder) throw err
    await warnClash($, holder, `it registered /${spec.name} first`)
  }
}

/** The old local copy no longer shares the pane id, but still opens a second, outdated board. */
async function checkOldCopy($: EngineInterface) {
  try {
    const r = await $.process.run(['claude', 'plugin', 'list', '--json'], { timeoutMs: 15000 })
    if ((JSON.parse(r.stdout) as any[]).some(p => p.enabled && String(p.id).split('@')[0] === OLD_COPY))
      await warnClash($, OLD_COPY, 'this old local copy of the panel is also loaded and shows an outdated board')
  } catch {}
}

// ---- the mod ---------------------------------------------------------------------------------

/** Whether this session runs in the unigent home: the orchestrator. */
async function isOrchestrator($: EngineInterface): Promise<boolean> {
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
    await registerCommand($, { name: 'unigent', description: 'Open the live unigent control board' })
    await registerCommand($, {
      name: 'agent',
      description: "Open a project's live agent and chat with it: /agent <project>",
    })
    // every session loads the plugin: the orchestrator opens the board at once, any other session
    // only offers /unigent and /agent and starts polling when the owner opens it there
    // a reload from before the pane was renamed leaves the old one open
    try {
      if ((await $.ui.panes()).some(p => p.id === OLD_PANE)) await $.ui.close({ id: OLD_PANE })
    } catch {}
    if (await isOrchestrator($)) {
      void checkOldCopy($)
      await startPolling($)
      void openPane($, { id: PANE, columns: PANE_COLUMNS, title: 'unigent' })
    }
    return next(e)
  })

  on('command.run', { command: 'unigent' }, async $ => {
    titleQuiet = 0
    void checkOldCopy($)
    await startPolling($)
    await update($, view, () => '')
    await refreshBoard($)
    void refreshAgents($)
    if (!(await openPane($, { id: PANE, columns: PANE_COLUMNS, title: 'unigent', focus: true })))
      return { text: 'unigent board not opened: another plugin holds its pane.' }
    return { text: home ? 'unigent board opened.' : NO_HOME }
  })

  on('command.run', { command: 'agent' }, async ($, e) => {
    const arg = String((e as any).args ?? '').trim()
    if (!(await locate($))) return { text: NO_HOME }
    await startPolling($)
    await refreshBoard($)
    await refreshAgents($)
    const list = (await read($, agents)).filter(x => x.role === 'lead')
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

  // the hooks below must never break a session: whatever goes wrong, the event goes on as it was
  for (const key of KEYS) {
    on('ui.key', { component: 'Pane', requestId: PANE, key }, async ($, e, next) => {
      try {
        touchTitle($)
        if (await takeKey($, e)) return {}
      } catch {}
      return next(e)
    })
  }

  on('ui.focus', { component: 'Pane', requestId: PANE }, async ($, e, next) => {
    try {
      ring = String((e as any).element ?? '')
      if ((e as any).origin?.kind === 'person') touchTitle($)
      // the person moved the ring onto a row (Tab, the arrows, a click): that row is selected
      if ((e as any).origin?.kind === 'person' && ring.startsWith('row-') && !(await read($, view))) {
        const s = await snapshot($)
        const i = s.items.findIndex(x => `row-${x.id}` === ring)
        if (i >= 0) await choose($, s.curTab, s.items[i]!, i, false)
      }
    } catch {}
    return next(e)
  })

  on('ui.scroll', { component: 'Pane', requestId: PANE }, async ($, e, next) => {
    try {
      if ((e as any).origin?.kind === 'person') touchTitle($)
      if (await takeScroll($, e)) return {}
    } catch {}
    return next(e)
  })

  on('ui.close', { id: PANE }, async ($, e, next) => {
    titleDrawn = false
    stopTitle()
    return next(e)
  })

  on('state.set', { plugin: 'engine', key: 'focus' }, async ($, e, next) => {
    const result = await next(e)
    try {
      if ((e as any).value === 'focused') touchTitle($)
      else if ((e as any).value === 'blurred') stopTitle()
    } catch {}
    return result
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
