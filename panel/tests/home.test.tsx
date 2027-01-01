// Where the panel finds the home and the binary, and what it does without a home. All paths are invented.
import { expect, mock, test } from 'claude-code/testing'

import { render } from './draw'

const PANE_PROPS = {
  title: 'unigent',
  isFocused: true,
  bodyColumns: 70,
  placement: 'dock',
  scroll: { offset: 0, bodyRows: 40 },
  view: {},
}
const mount = ($: any, surface: string) =>
  $.ui.mount({ plugin: 'unigent', component: 'Pane', requestId: 'unigent-live', surface, props: PANE_PROPS })

/** the dock width each `ui.open` asked for */
const widths: unknown[] = []
/** files that `fs.stat` answers for, as written a minute ago; none unless a test names them */
const stats: Record<string, number> = {}

function machine(
  on: any,
  files: Record<string, string>,
  env: Record<string, string> = { HOME: '/home/sample' },
  opened: string[] = [],
  dirs = false,
  agentsOn: { agents?: string; attach?: () => any; attached?: unknown[] } = {},
  timers: number[] = [],
  ownClock = false,
) {
  const ran: { argv: string[]; cwd?: string }[] = []
  if (!ownClock)
    on('clock.every', (_: any, e: any) => {
      timers.push(e.ms)
      return { value: undefined }
    })
  on('env.get', (_: any, e: any) => ({ value: env[e.name] }))
  on('fs.read', (_: any, e: any) => {
    // the plugin's own manifest, wherever the plugin is loaded from
    if (e.path.endsWith('/.claude-plugin/plugin.json')) return { value: '{"version":"9.8.7"}' }
    const text = files[e.path]
    return text === undefined ? { deny: `ENOENT ${e.path}` } : { value: text }
  })
  on('fs.exists', (_: any, e: any) => ({ value: e.path in files }))
  on('fs.stat', (_: any, e: any) =>
    e.path in stats ? { value: { kind: 'file', size: stats[e.path], mtimeMs: Date.now() - 60000, isLink: false } } : dirs ? { value: { kind: 'dir', size: 0, mtimeMs: 0, isLink: false, realPath: e.path } } : { deny: `ENOENT ${e.path}` },
  )
  on('process.run', (_: any, e: any) => {
    ran.push({ argv: [...e.argv], cwd: e.init?.cwd ?? e.cwd })
    if (e.argv[1] === 'attach') {
      agentsOn.attached?.push({ argv: [...e.argv], terminal: e.init?.terminal, cwd: e.init?.cwd })
      return agentsOn.attach!()
    }
    const stdout = e.argv[0] === 'claude' ? (agentsOn.agents ?? '[]') : ''
    return { value: { exitCode: 0, stdout, stderr: '' } }
  })
  on('ui.open', (_: any, e: any) => {
    opened.push(e.id)
    widths.push(e.columns)
    return { value: { isPlaced: true } }
  })
  if (!agentsOn.attach) on('ui.toast', () => ({ value: undefined }))
  on('ui.status', () => ({ value: undefined }))
  return ran
}

const NOT_SET_UP = 'unigent home not set up: run /unigent:setup'

for (const [why, files] of [
  ['no config file', {}],
  ['a config file pointing at a folder with no registry', { '/home/sample/.config/unigent/home': '/gone\n' }],
] as const) {
  test(`no home (${why}): one line, nothing thrown`, async ($, on) => {
    const ran = machine(on, files)
    const said: any = await $.command.run({ command: 'unigent', args: '' } as any)
    expect(said.text).toBe(NOT_SET_UP)
    const agentSaid: any = await $.command.run({ command: 'agent', args: 'shop-api' } as any)
    expect(agentSaid.text).toBe(NOT_SET_UP)
    for (const surface of ['terminal', 'desktop']) {
      const ui = await mount($, surface)
      const drawn = JSON.stringify(await ui.drawn())
      expect(drawn).toContain(NOT_SET_UP)
      expect(drawn).not.toContain('cleanup')
      await ui.unmount()
    }
    // nothing of unigent's was started
    expect(ran.filter(r => r.argv[0] !== 'claude')).toEqual([])
  })
}

test('home from ~/.config/unigent/home, binary from the plugin', async ($, on) => {
  const ran = machine(on, {
    '/home/sample/.config/unigent/home': '/home/sample/uhome\n',
    '/home/sample/uhome/registry.md':
      '| Project | Path | Status | Session | Task | Updated | Task ID | Level |\n|---|---|---|---|---|---|---|---|\n' +
      '| shop-api | /work/shop-api | needs-input | - | search | - | 20260101-0900-sample-task | L1 |\n',
    '/work/shop-api/.git/unigent/tasks/20260101-0900-sample-task/result.md':
      '# Task result\nStatus: needs input\nQuestion: Count all rows (A) or only the shown ones (B)?\n',
  })
  const said: any = await $.command.run({ command: 'unigent', args: '' } as any)
  expect(said.text).toBe('unigent board opened.')
  const ui = await mount($, 'terminal')
  expect(JSON.stringify(await ui.drawn())).toContain('Count all rows')
  await ui.press({ key: 'row-shop-api' })
  await ui.input({ key: 'ans-shop-api', text: 'A' })
  const reply = ran.find(r => r.argv.includes('reply'))!
  expect(reply.argv[0]).toBe('bash')
  expect(reply.argv[1]).toMatch(/\/bin\/unigent$/)
  expect(reply.argv.slice(2)).toEqual(['reply', 'shop-api', 'A'])
  expect(reply.cwd).toBe('/home/sample/uhome')
  await ui.unmount()
})

test('a second open session that waits is the one answered, by name', async ($, on) => {
  const ran = machine(on, {
    '/home/sample/.config/unigent/home': '/home/sample/uhome\n',
    '/home/sample/uhome/registry.md':
      '| Project | Path | Status | Session | Task | Updated | Task ID | Level |\n|---|---|---|---|---|---|---|---|\n' +
      '| shop-api | /work/shop-api | working | bbbb2222 | export | - | 20260101-1000-export | L2 |\n',
    '/home/sample/uhome/projects/shop-api/sessions': 'aaaa1111\t20260101-0900-sample-task\tL3\tneeds-input\t-\n',
    '/work/shop-api/.git/unigent/tasks/20260101-0900-sample-task/result.md':
      '# Task result\nStatus: needs input\nQuestion: Count all rows (A) or only the shown ones (B)?\n',
  })
  await $.command.run({ command: 'unigent', args: '' } as any)
  const ui = await mount($, 'terminal')
  expect(JSON.stringify(await ui.drawn())).toContain('Count all rows')
  await ui.press({ key: 'row-shop-api' })
  await ui.input({ key: 'ans-shop-api', text: 'A' })
  const reply = ran.find(r => r.argv.includes('reply'))!
  expect(reply.argv.slice(2)).toEqual(['reply', 'shop-api', 'A', '--session', 'aaaa1111'])
  await ui.unmount()
})

// every session loads the plugin: nothing opens or polls anywhere but the orchestrator
function sessionStubs(on: any, cwd: string) {
  on('session.cwd', () => ({ value: cwd }))
  on('session.id', () => ({ value: 'cccc3333' }))
  on('command.register', (_: any, e: any) => ({ value: { command: e.name } }))
  on('session.start', () => ({ cwd }))
}
const HOME_FILES = {
  '/home/sample/.config/unigent/home': '/home/sample/uhome\n',
  '/home/sample/uhome/registry.md': '| Project | Path |\n|---|---|\n',
}

for (const [where, cwd, panes, timerCount] of [
  ['the unigent home', '/home/sample/uhome', 1, 2],
  ['a project folder', '/work/shop-api', 0, 0],
] as const) {
  test(`session start in ${where}: ${panes} pane(s), ${timerCount} timer(s)`, async ($, on) => {
    const opened: string[] = []
    const timers: number[] = []
    machine(on, HOME_FILES, { HOME: '/home/sample' }, opened, true, {}, timers)
    sessionStubs(on, cwd)
    await ($ as any).session.start({ cwd, source: 'startup' })
    expect(opened.length).toBe(panes)
    expect(timers.length).toBe(timerCount)
  })
}

test('in an agent session /unigent starts polling, once', async ($, on) => {
  const timers: number[] = []
  machine(on, HOME_FILES, { HOME: '/home/sample' }, [], false, {}, timers)
  await $.command.run({ command: 'unigent', args: '' } as any)
  await $.command.run({ command: 'unigent', args: '' } as any)
  expect(timers).toEqual([6000, 2500])
})

// opening an agent: in a terminal confirm first, in the background switch at once
const AGENT = { name: 'shop-api-20260101-0900-sample-task-L1', id: 'aaaa1111' }
const agentRow = { name: AGENT.name, id: AGENT.id, sessionId: 'aaaa1111-0000', state: 'blocked' }

async function attachSetup($: any, on: any, attach: () => any, self?: 'background' | 'interactive', ownClock = false, files: Record<string, string> = {}) {
  const copied: string[] = []
  const toasts: string[] = []
  const attached: { argv: string[]; terminal?: boolean; cwd?: string }[] = []
  const agents = [agentRow, ...(self ? [{ sessionId: 'cccc3333', kind: self }] : [])]
  // one object, so a test can add files while the panel runs
  Object.assign(files, {
    '/home/sample/.config/unigent/home': '/home/sample/uhome\n',
    '/home/sample/uhome/registry.md':
      '| Project | Path | Status | Session | Task | Updated | Task ID | Level |\n|---|---|---|---|---|---|---|---|\n' +
      `| shop-api | /work/shop-api | working | ${AGENT.id} | search | - | 20260101-0900-sample-task | L1 |\n`,
  })
  machine(
    on,
    files,
    { HOME: '/home/sample' },
    [],
    false,
    { agents: JSON.stringify(agents), attach, attached },
    [],
    ownClock,
  )
  on('ui.copy', (_: any, e: any) => {
    copied.push(e.text)
    return { value: { isCopied: true } }
  })
  on('ui.toast', (_: any, e: any) => {
    toasts.push(e.text)
    return { value: undefined }
  })
  if (self) {
    sessionStubs(on, '/work/elsewhere')
    await $.session.start({ cwd: '/work/elsewhere', source: 'startup' })
  }
  await $.command.run({ command: 'agent', args: 'shop-api' } as any)
  return { copied, toasts, attached }
}

const OK = () => ({ value: { exitCode: 0, stdout: '', stderr: '' } })
const drawnText = async (ui: any) => JSON.stringify(await ui.drawn())

test('chat asks first; Open now hands the terminal over', async ($, on) => {
  const { attached } = await attachSetup($, on, OK, 'interactive')
  const ui = await mount($, 'terminal')
  expect((await ui.find({ key: 'attach-main' }))?.type).toBe('Button')
  await ui.press({ key: 'attach-main' })
  expect(attached).toEqual([])
  expect(await drawnText(ui)).toContain('Back to unigent: ← then Esc')
  await ui.press({ key: 'open-now' })
  expect(attached).toEqual([{ argv: ['claude', 'attach', AGENT.id], terminal: true, cwd: '/home/sample/uhome' }])
  await ui.press({ key: 'back' })
  expect(await ui.find({ key: 'chat-shop-api' })).toBeUndefined()
  // the project has a session, so its row opens the agents and the session's row the detail
  await ui.press({ key: 'row-shop-api' })
  // its task is finished with nothing to watch, so it starts closed
  await ui.press({ key: 'row-shop-api/task:20260101-0900-sample-task' })
  await ui.press({ key: 'row-shop-api/aaaa1111-0000' })
  for (const key of ['chat-shop-api', 'peek-shop-api']) expect((await ui.find({ key }))?.type).toBe('Button')
  await ui.press({ key: 'chat-shop-api' })
  expect(await ui.find({ key: 'open-now' })).toBeDefined()
  await ui.unmount()
})

// The kit's press also waits for work the handler left running, except work asleep on mock.clock. So
// `claude attach` sleeps on a clock nobody advances: it never resolves, and a handler that awaited it
// would hang this press.
test('open-now resolves although claude attach never returns', async ($, on) => {
  const clock = mock.clock(on)
  let returned = false
  const never = async () => {
    await clock.sleep(1e12)
    returned = true
    return OK()
  }
  const { attached } = await attachSetup($, on, never, undefined, true)
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'attach-main' })
  await ui.press({ key: 'open-now' })
  expect(attached.length).toBe(1)
  expect(returned).toBe(false)
  await ui.unmount()
})

test('background orchestrator: chat tries the direct switch first, with no banner', async ($, on) => {
  const { attached, copied } = await attachSetup($, on, OK, 'background')
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'attach-main' })
  expect(attached).toEqual([{ argv: ['claude', 'attach', AGENT.id], terminal: true, cwd: '/home/sample/uhome' }])
  for (const key of ['open-now', 'switch-ok']) expect(await ui.find({ key })).toBeUndefined()
  expect(copied).toEqual([])
  await ui.unmount()
})

for (const [how, attach, why] of [
  ['refused', () => ({ deny: 'no terminal to hand over' }), 'no terminal to hand over'],
  ['refused while busy', () => ({ deny: 'a question is open' }), 'a question is open'],
  ['ending in an error', () => ({ value: { exitCode: 1, stdout: '', stderr: '' } }), 'claude attach exited with 1'],
] as const) {
  test(`background orchestrator: a switch ${how} falls back to the notice, with the reason`, async ($, on) => {
    const { attached, copied } = await attachSetup($, on, attach, 'background')
    const ui = await mount($, 'terminal')
    await ui.press({ key: 'attach-main' })
    expect(attached.length).toBe(1)
    expect(await ui.find({ key: 'switch-ok' })).toBeDefined()
    const drawn = await drawnText(ui)
    expect(drawn).toContain('Switch the main window to')
    // the reason is wrapped over the box's lines
    for (const word of why.split(' ')) expect(drawn).toContain(word)
    expect(copied).toEqual(['shop-api'])
    await ui.unmount()
  })
}

test('background orchestrator: the press resolves although claude attach never returns', async ($, on) => {
  const clock = mock.clock(on)
  const never = async () => {
    await clock.sleep(1e12)
    return OK()
  }
  const { attached } = await attachSetup($, on, never, 'background', true)
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'attach-main' })
  expect(attached.length).toBe(1)
  expect(await ui.find({ key: 'switch-ok' })).toBeUndefined()
  await ui.unmount()
})

// the notice only comes after a direct switch that did not work
const REFUSED = () => ({ deny: 'no terminal to hand over' })

test('the switch banner is a box that says why; × closes it', async ($, on) => {
  await attachSetup($, on, REFUSED, 'background')
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'attach-main' })
  const drawn = await drawnText(ui)
  expect(drawn).toContain('"borderStyle":"round"')
  expect(drawn).toContain("Couldn't switch from here")
  expect(drawn).not.toContain('got it')
  await ui.press({ key: 'switch-ok' })
  expect(await ui.find({ key: 'switch-ok' })).toBeUndefined()
  await ui.unmount()
})

test('the switch banner stays over a refresh, and goes on the first one after the owner moved off the agent', async ($, on) => {
  const clock = mock.clock(on)
  await attachSetup($, on, REFUSED, 'background', true)
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'attach-main' })
  await clock.advance(6000)
  expect(await ui.find({ key: 'switch-ok' })).toBeDefined()
  await ui.press({ key: 'back' })
  await clock.advance(6000)
  expect(await ui.find({ key: 'switch-ok' })).toBeUndefined()
  await ui.unmount()
})

test('the switch banner closes once the agent has a new message: the owner reached it', async ($, on) => {
  const clock = mock.clock(on)
  const files: Record<string, string> = {}
  const log = '/home/sample/.claude/projects/p/aaaa1111-0000.jsonl'
  on('fs.list', (_: any, e: any) => ({
    value: e.path === '/home/sample/.claude/projects' ? [{ name: 'p', kind: 'dir' as const, size: 0, mtimeMs: 0, isLink: false }] : [],
  }))
  stats[log] = 200
  await attachSetup($, on, REFUSED, 'background', true, files)
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'attach-main' })
  await clock.advance(6000)
  expect(await ui.find({ key: 'switch-ok' })).toBeDefined()
  files[log] = JSON.stringify({ type: 'user', timestamp: new Date().toISOString(), message: { content: 'hello' } }) + '\n'
  await clock.advance(6000)
  expect(await ui.find({ key: 'switch-ok' })).toBeUndefined()
  delete stats[log]
  await ui.unmount()
})

test('a refused attach outside the background gives the steps without the reason line', async ($, on) => {
  await attachSetup($, on, () => ({ deny: 'no terminal to hand over' }))
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'attach-main' })
  await ui.press({ key: 'open-now' })
  expect(await drawnText(ui)).not.toContain("Couldn't switch from here")
  await ui.unmount()
})

test('claude attach refused while busy: nothing thrown, the command is copied and a toast says so', async ($, on) => {
  const { copied, toasts, attached } = await attachSetup($, on, () => ({ deny: 'a question is open' }))
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'attach-main' })
  await ui.press({ key: 'open-now' })
  expect(attached.length).toBe(1)
  expect(copied).toEqual([`claude attach ${AGENT.id}`])
  expect(toasts.at(-1)).toContain('attach command copied')
  await ui.unmount()
})

test('claude attach refused otherwise: nothing thrown, the switch banner says how', async ($, on) => {
  const { toasts } = await attachSetup($, on, () => ({ deny: 'no terminal to hand over' }))
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'attach-main' })
  await ui.press({ key: 'open-now' })
  expect(await ui.find({ key: 'switch-ok' })).toBeDefined()
  expect(toasts.at(-1)).toContain('agent list')
  await ui.unmount()
})

test('one detail shows at a time, in place of the list', async ($, on) => {
  const row = (name: string) => `| ${name} | /work/${name} | idle | - | search | - | 20260101-0900-sample-task | L1 |\n`
  machine(on, {
    '/home/sample/.config/unigent/home': '/home/sample/uhome\n',
    '/home/sample/uhome/registry.md':
      '| Project | Path | Status | Session | Task | Updated | Task ID | Level |\n|---|---|---|---|---|---|---|---|\n' +
      row('shop-api') +
      row('docs-site'),
    '/work/shop-api/.git/unigent/tasks/20260101-0900-sample-task/result.md': 'Status: done\nSummary: Sample shop summary.\n',
    '/work/docs-site/.git/unigent/tasks/20260101-0900-sample-task/result.md': 'Status: done\nSummary: Sample docs summary.\n',
  })
  await $.command.run({ command: 'unigent', args: '' } as any)
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'row-shop-api' })
  expect(await drawnText(ui)).toContain('Sample shop summary.')
  expect(await ui.find({ key: 'row-docs-site' })).toBeUndefined()
  await ui.press({ key: 'back-list' })
  await ui.press({ key: 'row-docs-site' })
  expect(await drawnText(ui)).toContain('Sample docs summary.')
  expect(await drawnText(ui)).not.toContain('Sample shop summary.')
  await ui.unmount()
})

test('the header is the block-letter title with the running plugin version', async ($, on) => {
  machine(on, {
    '/home/sample/.config/unigent/home': '/home/sample/uhome\n',
    '/home/sample/uhome/registry.md': '| Project | Path |\n|---|---|\n',
  })
  await $.command.run({ command: 'unigent', args: '' } as any)
  const ui = await mount($, 'terminal')
  const drawn = render(await ui.drawn(), 70).join('\n')
  expect(drawn).toContain('█ █ █▄ █ █ █▀▀ █▀▀ █▄ █ ▀█▀')
  expect(drawn).toContain('v9.8.7')
  await ui.unmount()
})

// dispatch.sh writes a queue row's date and time in one cell, the ledger's in two
test('real queue.md and ledger.md rows show in their tabs', async ($, on) => {
  machine(on, {
    '/home/sample/.config/unigent/home': '/home/sample/uhome\n',
    '/home/sample/uhome/registry.md': '| Project | Path |\n|---|---|\n',
    '/home/sample/uhome/queue.md':
      '# Queue\n\n| Date | Project | Level | Brief | Reason |\n| --- | --- | --- | --- | --- |\n' +
      '| 2026-01-02 09:12 | docs-site | L1 | briefs/links.md | daily cap |\n',
    '/home/sample/uhome/ledger.md':
      '# Ledger\n\n| Date | Time | Task ID | Project | Level | Model | Event | Outcome |\n| --- | --- | --- | --- | --- | --- | --- | --- |\n' +
      '| 2026-01-02 | 09:10 | 20260102-0910-links | docs-site | L1 | sample-model | refused | daily cap |\n',
  })
  await $.command.run({ command: 'unigent', args: '' } as any)
  const ui = await mount($, 'terminal')
  const rows = async () => render(await ui.drawn(), 70).filter(l => l.includes('docs-site'))
  await ui.press({ key: 'tab-queue' })
  expect(await rows()).toHaveLength(1)
  expect((await rows())[0]).toMatch(/01-02 09:12 +docs-site +L1 +daily cap/)
  await ui.press({ key: 'tab-ledger' })
  expect((await rows())[0]).toMatch(/✕ 01-02 09:10 +docs-site +refused +daily cap/)
  await ui.unmount()
})

test('every open of the panel asks for the wide dock', async ($, on) => {
  machine(on, {})
  widths.length = 0
  await $.command.run({ command: 'unigent', args: '' } as any)
  expect(widths).toEqual([500])
})

test('helpers and other sessions are read from disk and listed under their project', async ($, on) => {
  const session = '11111111-0000-4000-8000-000000000000'
  const dir = `/home/sample/.claude/projects/-work-shop-api/${session}`
  const rows = [
    { sessionId: session, id: '11111111', name: 'shop-api-20260101-0900-sample-task-L3', state: 'working', kind: 'background' },
    { sessionId: '22222222-0000-4000-8000-000000000000', cwd: '/work/shop-api/sub', status: 'idle', kind: 'interactive' },
    { sessionId: '33333333-0000-4000-8000-000000000000', cwd: '/work/elsewhere', status: 'busy', kind: 'interactive' },
  ]
  const files: Record<string, string> = {
    '/home/sample/.config/unigent/home': '/home/sample/uhome\n',
    '/home/sample/uhome/registry.md':
      '| Project | Path | Status | Session | Task | Updated | Task ID | Level | Group | Tool | Paused | Base |\n' +
      '|---|---|---|---|---|---|---|---|---|---|---|---|\n' +
      '| shop-api | /work/shop-api | working | 11111111 | redesign | - | 20260101-0900-sample-task | L3 | - | - | - | dev |\n',
    [`${dir}.jsonl`]: '',
    [`${dir}/subagents/agent-aa.meta.json`]: JSON.stringify({ agentType: 'unigent:builder', description: 'Build the sample page', finished: true }),
    [`${dir}/subagents/agent-aa.jsonl`]: '{"timestamp":"2026-01-01T09:00:00Z"}\n',
  }
  on('fs.list', (_: any, e: any) => ({
    value: e.path.endsWith('/projects')
      ? [{ name: '-work-shop-api', kind: 'dir', size: 0, mtimeMs: 0, isLink: false }]
      : e.path === `${dir}/subagents`
        ? [{ name: 'agent-aa.meta.json', kind: 'file', size: 0, mtimeMs: 0, isLink: false }, { name: 'agent-aa.jsonl', kind: 'file', size: 0, mtimeMs: 0, isLink: false }]
        : [],
  }))
  for (const [path, text] of Object.entries(files)) if (path.startsWith(dir)) stats[path] = text.length
  files[`${dir}/subagents`] = ''
  machine(on, files, { HOME: '/home/sample' }, [], false, { agents: JSON.stringify(rows) })
  await $.command.run({ command: 'unigent', args: '' } as any)
  // /agent waits for the sessions to be read
  await $.command.run({ command: 'agent', args: 'nothing-by-this-name' } as any)
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'row-shop-api' })
  const lines = render(await ui.drawn(), 70)
  const at = lines.findIndex(l => l.includes('▾ shop-api'))
  expect(lines[at]).toContain('◆ Claude Code')
  expect(lines[at + 1]).toMatch(/▾ Sample task +working +◆ Claude Code +1 working/)
  expect(lines[at + 2]).toMatch(/├─ ● lead +working/)
  expect(lines[at + 3]).toMatch(/└─ ✓ builder +done +◆ Claude Code +Build the…/)
  expect(lines[at + 4]).toMatch(/└─ · session +idle/)
  await ui.unmount()
})
