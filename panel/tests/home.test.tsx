// Where the panel finds the home and the binary, and what it does without a home. All paths are invented.
import { expect, test } from 'claude-code/testing'

const PANE_PROPS = {
  title: 'unigent',
  isFocused: true,
  bodyColumns: 70,
  placement: 'dock',
  scroll: { offset: 0, bodyRows: 40 },
  view: {},
}
const mount = ($: any, surface: string) =>
  $.ui.mount({ plugin: 'unigent', component: 'Pane', requestId: 'unigent-board', surface, props: PANE_PROPS })

function machine(
  on: any,
  files: Record<string, string>,
  env: Record<string, string> = { HOME: '/home/sample' },
  opened: string[] = [],
  dirs = false,
  agentsOn: { agents?: string; attach?: () => any; attached?: unknown[] } = {},
) {
  const ran: { argv: string[]; cwd?: string }[] = []
  on('env.get', (_: any, e: any) => ({ value: env[e.name] }))
  on('fs.read', (_: any, e: any) => {
    const text = files[e.path]
    return text === undefined ? { deny: `ENOENT ${e.path}` } : { value: text }
  })
  on('fs.exists', (_: any, e: any) => ({ value: e.path in files }))
  on('fs.stat', (_: any, e: any) =>
    dirs ? { value: { kind: 'dir', size: 0, mtimeMs: 0, isLink: false, realPath: e.path } } : { deny: `ENOENT ${e.path}` },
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
  await ui.input({ key: 'ans-shop-api', text: 'A' })
  const reply = ran.find(r => r.argv.includes('reply'))!
  expect(reply.argv[0]).toBe('bash')
  expect(reply.argv[1]).toMatch(/\/bin\/unigent$/)
  expect(reply.argv.slice(2)).toEqual(['reply', 'shop-api', 'A'])
  expect(reply.cwd).toBe('/home/sample/uhome')
  await ui.unmount()
})

// every session loads the plugin: the board must not open itself anywhere but the orchestrator
for (const [where, cwd, opens] of [
  ['the unigent home', '/home/sample/uhome', 1],
  ['a project folder', '/work/shop-api', 0],
] as const) {
  test(`session start in ${where} opens the board ${opens} time(s)`, async ($, on) => {
    const opened: string[] = []
    const files = {
      '/home/sample/.config/unigent/home': '/home/sample/uhome\n',
      '/home/sample/uhome/registry.md': '| Project | Path |\n|---|---|\n',
    }
    machine(on, files, { HOME: '/home/sample' }, opened, true)
    on('session.cwd', () => ({ value: cwd }))
    on('session.id', () => ({ value: 'cccc3333' }))
    on('command.register', (_: any, e: any) => ({ value: { command: e.name } }))
    on('clock.every', () => ({ value: undefined }))
    on('session.start', () => ({ cwd }))
    await ($ as any).session.start({ cwd, source: 'startup' })
    expect(opened.length).toBe(opens)
  })
}

// attaching to an agent: the Buttons, and a terminal that can't be handed over
const AGENT = { name: 'shop-api-20260101-0900-sample-task-L1', id: 'aaaa1111' }
const AGENTS_JSON = JSON.stringify([{ name: AGENT.name, id: AGENT.id, sessionId: 'aaaa1111-0000', state: 'blocked' }])

async function attachSetup($: any, on: any, attach: () => any) {
  const copied: string[] = []
  const toasts: string[] = []
  const attached: { argv: string[]; terminal?: boolean; cwd?: string }[] = []
  machine(
    on,
    {
      '/home/sample/.config/unigent/home': '/home/sample/uhome\n',
      '/home/sample/uhome/registry.md':
        '| Project | Path | Status | Session | Task | Updated | Task ID | Level |\n|---|---|---|---|---|---|---|---|\n' +
        `| shop-api | /work/shop-api | working | ${AGENT.id} | search | - | 20260101-0900-sample-task | L1 |\n`,
    },
    { HOME: '/home/sample' },
    [],
    false,
    { agents: AGENTS_JSON, attach, attached },
  )
  on('ui.copy', (_: any, e: any) => {
    copied.push(e.text)
    return { value: { isCopied: true } }
  })
  on('ui.toast', (_: any, e: any) => {
    toasts.push(e.text)
    return { value: undefined }
  })
  await $.command.run({ command: 'agent', args: 'shop-api' } as any)
  return { copied, toasts, attached }
}

const OK = () => ({ value: { exitCode: 0, stdout: '', stderr: '' } })

test('the chat view draws the primary attach Button, the board an open ⤢ Button', async ($, on) => {
  const { attached } = await attachSetup($, on, OK)
  const ui = await mount($, 'terminal')
  const main: any = await ui.find({ key: 'attach-main' })
  expect(main?.type).toBe('Button')
  expect(main?.props?.variant).toBe('primary')
  await ui.press({ key: 'attach-main' })
  expect(attached).toEqual([{ argv: ['claude', 'attach', AGENT.id], terminal: true, cwd: '/home/sample/uhome' }])
  await ui.press({ key: 'back' })
  const row: any = await ui.find({ key: 'att-shop-api' })
  expect(row?.type).toBe('Button')
  expect(JSON.stringify(row)).toContain('open ⤢')
  await ui.unmount()
})

test('claude attach refused: nothing thrown, the command is copied and a toast says so', async ($, on) => {
  const { copied, toasts, attached } = await attachSetup($, on, () => ({ deny: 'no terminal to hand over' }))
  const ui = await mount($, 'terminal')
  await ui.press({ key: 'attach-main' })
  expect(attached.length).toBe(1)
  expect(copied).toEqual([`claude attach ${AGENT.id}`])
  expect(toasts.at(-1)).toContain("couldn't open it here")
  expect(toasts.at(-1)).toContain('attach command copied')
  await ui.unmount()
})
