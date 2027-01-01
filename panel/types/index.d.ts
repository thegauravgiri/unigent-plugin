export type Proj = {
  name: string
  status: string
  path: string
  session: string
  taskId: string
  level: string
  task: string
  summary: string
  question: string
  nextStep: string
  /** the result's Status: line (done, needs input, failed) */
  resultStatus: string
  /** when result.md was last written, epoch ms; 0 when there is none */
  resultAt: number
  branch: string
  /** the registry's Base column: the branch task branches are cut from */
  base: string
  /** the agent tool of the latest session, only when it is not Claude Code */
  tool?: string
  /** the project's other open sessions (`project-slots`): the row above holds only the latest dispatched one */
  others?: OtherSession[]
}
export type OtherSession = {
  session: string
  taskId: string
  level: string
  status: string
  summary?: string
  question?: string
  nextStep?: string
  resultStatus?: string
  resultAt?: number
  branch?: string
}
export type Board = {
  projects: Proj[]
  queued: number
  today: number
  at: string
  /** no unigent home is configured */
  noHome?: boolean
  /** the running unigent plugin's version */
  version?: string
}

/** Where the owner is: each view's selected row, and the row whose detail shows. */
export type Nav = {
  sel: Record<string, { id: string; index: number }>
  open: { tab: string; id: string } | null
}

/** Ledger and queue rows as cells (the file's columns, trimmed). Newest ledger row first. */
export type Lists = { ledger: string[][]; queue: string[][] }

/** A subagent a session started, from the files Claude Code keeps beside that session's transcript. */
export type Helper = {
  id: string
  /** builder, designer, researcher, verifier or another agent type */
  role: string
  /** the task it was given, in the few words its lead wrote */
  what: string
  state: 'working' | 'done' | 'idle'
  startedAt: number
  /** when its transcript was last written, epoch ms */
  lastAt: number
  /** what its latest reply ran on, from its transcript; absent when not written there */
  model?: string
  effort?: string
  /** the task it was started for and that task's goal, when its session has since moved to another */
  taskId?: string
  goal?: string
}

/** An open Claude session of a project, as `claude agents --json` lists it. */
export type LiveAgent = {
  /** short id, e.g. 138ad7bf */
  id: string
  /** full session uuid */
  sessionId: string
  /** session name, e.g. shop-api-20260101-0900-fix-the-slow-search-L1 */
  name: string
  project: string
  /** lead: a session unigent dispatched; session: any other open session in the project's folder */
  role: 'lead' | 'session'
  helpers: Helper[]
  taskId: string
  level: string
  /** set when it runs on another agent tool than Claude Code: it cannot be opened or messaged live */
  tool?: string
  /** what its latest reply ran on, from its transcript; absent when not written there */
  model?: string
  effort?: string
  /** working | blocked | ... */
  state: string
  startedAt: number
  goal: string
  /** what it is doing or last said, one short line */
  last: string
  /** the first sentence of its latest message (a result's summary), never a tool call */
  said?: string
  /** true when this is the project's current registry session (unigent reply targets it) */
  isCurrent: boolean
  /** the project's unigent status (needs-input means the agent asked the owner something) */
  regStatus: string
  /** when its transcript was last written, epoch ms */
  lastAt: number
  /** its latest result in the transcript (newer than result.md after a follow-up turn) */
  resultStatus: string
  resultSummary: string
  resultNext: string
  /** local HH:MM of that result; '' when none */
  resultTs: string
  /** when the current turn began (the owner's or unigent's last message), epoch ms */
  turnAt?: number
}

/** What a task's folder says about it: its brief and its newest result.md. */
export type TaskDoc = {
  goal: string
  doneWhen: string
  resultStatus: string
  resultSummary: string
  question: string
  /** when that result.md was written, epoch ms; 0 when there is none */
  resultAt: number
}

/** unigent's verdict on closing one task session. */
export type Closable = { ok: boolean; done: boolean; why: string }

/** The confirm in progress: one session after the other, each with its own y / n. */
export type Closing = { project: string; queue: { id: string; label: string }[]; total: number; finished: boolean; busy: boolean }

/** One line of an agent's live stream. */
export type Row = {
  kind: 'text' | 'tool' | 'result' | 'you'
  text: string
  /** local HH:MM */
  ts: string
  isError?: boolean
}

/** A message the owner typed in the panel. */
export type Sent = { text: string; at: number; status: 'sending' | 'delivered' | 'failed'; note?: string }

declare module 'claude-code' {
  interface PluginState {
    unigent: {
      board: Shaped<Board>
      expanded: Shaped<string[]>
      agents: Shaped<LiveAgent[]>
      streams: Shaped<Record<string, Row[]>>
      sent: Shaped<Record<string, Sent[]>>
      openPanes: Shaped<string[]>
      /** '' = the board; else the name of the agent shown in the same pane */
      view: Shaped<string>
      /** what the owner is typing, per agent name or `answer:<project>` */
      draft: Shaped<Record<string, string>>
      /** when the owner last opened each project's chat, epoch ms (for unread dots) */
      seen: Shaped<Record<string, number>>
      /** the board's main view: projects (default), ledger, queue or questions */
      tab: Shaped<string>
      lists: Shaped<Lists>
      nav: Shaped<Nav>
      /** what may be closed, by project and session id */
      closable: Shaped<Record<string, Record<string, Closable>>>
      /** briefs and results of the tasks whose details were opened, by `<project>/<task id>` */
      taskdocs: Shaped<Record<string, TaskDoc>>
      /** the close being confirmed, or null */
      closing: Shaped<Closing | null>
    }
  }
}
