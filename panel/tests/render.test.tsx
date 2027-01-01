// Draws the panel through the real engine with seeded state and prints an ASCII
// approximation of each view, so the layout can be read and critiqued. The fixtures are invented.
// Run: claude plugin test . from the plugin root   (output lines start with "FRAME|")
import { expect, test } from 'claude-code/testing'

import { cells, cellsOf, printFrame, render } from './draw'
import { optionsOf } from '../model'
import { FIX, FULL } from './fixtures'

declare const console: { log: (s: string) => void }

const SHAPES: Record<string, string> = {
  board: 'board-6',
  expanded: 'expanded-1',
  agents: 'agents-6',
  streams: 'streams-2',
  sent: 'sent-2',
  view: 'view-1',
  draft: 'draft-1',
  tab: 'tab-1',
  lists: 'lists-1',
  nav: 'nav-1',
}

const EMPTY = { board: { projects: [], queued: 0, today: 0, at: '10:30', version: '0.4.0' }, agents: [], lists: { ledger: [], queue: [] } }

const props = (cols: number, bodyRows: number, placement = 'dock') => ({
  title: 'unigent',
  isFocused: true,
  bodyColumns: cols,
  placement,
  scroll: { offset: 0, bodyRows },
  view: {},
})

// seeded keys are served from the test; the rest (such as the tab, once pressed) go to the engine's own state
function mount($: any, on: any, state: Record<string, unknown>, cols: number, bodyRows = 30, placement = 'dock') {
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('state.get', ((_: any, e: any, next: any) =>
    e.key in state ? { value: { value: { shape: SHAPES[e.key], value: state[e.key] }, version: 1 } } : next(e)) as any)
  return $.ui.mount({
    plugin: 'unigent',
    component: 'Pane',
    requestId: 'unigent-live',
    surface: 'terminal',
    props: props(cols, bodyRows, placement),
  } as any)
}

/** The drawing's lines; fails on a row that had to wrap, a line into the right margin or a pane too tall. */
async function drawn(ui: any, cols: number, bodyRows: number): Promise<string[]> {
  const wrapped: string[] = []
  const lines = render(await ui.drawn(), cols, false, wrapped)
  expect(wrapped).toEqual([])
  expect(lines.filter(l => cells(l) > cols - 1)).toEqual([])
  expect(lines.length).toBeLessThanOrEqual(bodyRows)
  return lines
}

/** The last row with anything on it: the tab row, in every view of the board. */
const lastRow = (lines: string[]) => [...lines].reverse().find(l => l.trim() !== '')!

// ---- frames ------------------------------------------------------------------------------

const TAB_IDS = ['projects', 'ledger', 'queue', 'questions']
const SHOP = `shop-api/${FULL.agents[0]!.sessionId}`
const open = (tab: string, id: string) => ({ sel: { [tab]: { id, index: 0 } }, open: { tab, id } })
const ledgerId = (i: number) => `${FULL.lists.ledger[i]!.join('|')}#1`
const queueId = (i: number) => `${FULL.lists.queue[i]!.join('|')}#1`

for (const cols of [44, 70, 100]) {
  test(`frames: the four tabs at ${cols} columns`, async ($, on) => {
    const state: Record<string, unknown> = { ...FULL }
    for (const tab of TAB_IDS) state[`tab:${tab}`] = tab
    let current = 'projects'
    on('state.get', ((_: any, e: any, next: any) => {
      if (e.key === 'tab') return { value: { value: { shape: SHAPES.tab, value: current }, version: 1 } }
      return e.key in FULL ? { value: { value: { shape: SHAPES[e.key], value: (FULL as any)[e.key] }, version: 1 } } : next(e)
    }) as any)
    for (const tab of TAB_IDS) {
      current = tab
      const ui = await $.ui.mount({ plugin: 'unigent', component: 'Pane', requestId: 'unigent-live', surface: 'terminal', props: props(cols, 30) } as any)
      const lines = await drawn(ui, cols, 30)
      console.log(printFrame(`${tab} (${cols} cols)`, cols, 30, lines))
      expect(lines.length).toBe(30)
      expect(lastRow(lines)).toContain(cols >= 42 ? 'Questions' : 'Qs')
      await ui.unmount()
    }
  })
}

const DETAILS: [string, number, number, string, Record<string, unknown>, string[]][] = [
  ['detail · project with a question', 44, 32, 'projects', open('projects', 'docs-site'), ['QUESTION', 'optb', 'Enter to type', 'o: chat', 'v: peek']],
  ['detail · project with a question', 70, 32, 'projects', open('projects', 'docs-site'), ['QUESTION', 'click a letter', 'o: chat', 'v: peek']],
  ['detail · running project', 70, 30, 'projects', open('projects', 'shop-api'), ['NOW', 'TURN', 's: pause', 'feature/faster-search']],
  ['detail · registry fields', 70, 40, 'projects', open('projects', 'shop-api'), ['LAST TASK', 'BASE', 'dev', 'LEVEL', 'PATH', '/work/shop-api', 'SESSION', 'aaaa1111']],
  ['detail · finished project', 70, 30, 'projects', open('projects', 'notes-cli'), ['SUMMARY', 'NEXT STEP', 'feature/export']],
  ['detail · ledger row', 70, 30, 'ledger', open('ledger', ledgerId(3)), ['DATE', 'sample-model', 'OUTCOME', 'raise the cap']],
  ['detail · queue row', 70, 30, 'queue', open('queue', queueId(1)), ['QUEUED', 'BRIEF', 'checkout-retries.md', 'REASON']],
  ['detail · question from the Questions tab', 70, 32, 'questions', open('questions', 'docs-site'), ['QUESTION', 'click a letter']],
]

for (const [what, cols, rows, tab, nav, shows] of DETAILS) {
  test(`frames: ${what} at ${cols} columns`, async ($, on) => {
    const ui = await mount($, on, { ...FULL, tab, nav }, cols, rows)
    const lines = await drawn(ui, cols, rows)
    console.log(printFrame(`${what} (${cols} cols)`, cols, rows, lines))
    const text = lines.join('\n')
    // the option buttons are found by key, the rest by what they say
    for (const want of shows)
      if (want === 'optb') expect(await ui.find({ key: 'optb-docs-site-A' })).toBeDefined()
      else expect(text).toContain(want)
    expect(text).toContain('← ')
    expect(text).not.toContain('b: ')
    expect(text).toContain('esc back')
    expect(lastRow(lines)).toContain(cols >= 42 ? 'Questions' : 'Qs')
    await ui.unmount()
  })
}

test('frames: an empty view', async ($, on) => {
  const ui = await mount($, on, { ...EMPTY, tab: 'queue' }, 70, 20)
  const lines = await drawn(ui, 70, 20)
  console.log(printFrame('empty queue (70 cols)', 70, 20, lines))
  expect(lines.join('\n')).toContain('Nothing is queued.')
  expect(lines.join('\n')).not.toContain('WHEN')
  await ui.unmount()
})

const EMPTY_LINES: [string, string][] = [
  ['projects', 'No projects registered yet.'],
  ['ledger', 'Nothing in the ledger yet.'],
  ['queue', 'Nothing is queued.'],
  ['questions', 'No questions waiting for you.'],
]

test('every tab says so in one line when it is empty', async ($, on) => {
  const ui = await mount($, on, EMPTY, 70, 24)
  for (const [tab, line] of EMPTY_LINES) {
    await ui.press({ key: `tab-${tab}` })
    const lines = await drawn(ui, 70, 24)
    expect(lines.filter(l => l.includes(line)).length).toBe(1)
    expect(lines.join('\n')).not.toContain(' of ')
    if (tab === 'projects') expect(lines.join('\n')).toContain('cleanup')
  }
  await ui.unmount()
})

test('until the first read ends the list says it is loading', async ($, on) => {
  const ui = await mount($, on, { ...EMPTY, board: { ...EMPTY.board, at: '' } }, 70, 24)
  const text = (await drawn(ui, 70, 24)).join('\n')
  expect(text).toContain('loading…')
  expect(text).not.toContain('No projects registered yet.')
  await ui.unmount()
})

// ---- the title ---------------------------------------------------------------------------

const BLOCKS = '█▄█ █ ▀█ █ █▄█'

test('the title is compact and never wraps below 42 inner columns', async ($, on) => {
  const many = { ...FULL, board: { ...FULL.board, version: '0.10.12' } }
  const ui = await mount($, on, many, 30, 30)
  for (let cols = 30; cols <= 48; cols++) {
    await ui.redraw(props(cols, 30) as any)
    const lines = await drawn(ui, cols, 30)
    const text = lines.join('\n')
    expect(text).toContain('10:30')
    if (cols < 44) {
      expect(text).toContain('UNIGENT')
      expect(text).not.toContain(BLOCKS)
    } else expect(text).toContain(BLOCKS)
  }
  await ui.redraw(props(44, 30) as any)
  // the waiting count goes before the version does
  const text = (await drawn(ui, 44, 30)).join('\n')
  expect(text).toContain('v0.10.12')
  expect(text).not.toContain('▲ 2  ')
  await ui.redraw(props(30, 30) as any)
  expect((await drawn(ui, 30, 30))[1]).toContain('UNIGENT v0.10.12')
  await ui.unmount()
})

test('the full title runs from a reddish first cell to a bluish last one', async ($, on) => {
  on('clock.every', () => ({ value: undefined }))
  const ui = await mount($, on, FULL, 70, 30)
  const colours: string[] = []
  const walk = (n: any) => {
    if (n?.type === 'Raster') for (const c of cellsOf(n.props.cells)) colours.push('#' + c[1]!.toString(16).padStart(6, '0'))
    for (const c of n?.children ?? []) walk(c)
  }
  walk(await ui.drawn())
  const rgb = (hex: string) => [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16))
  const [r1, g1, b1] = rgb(colours[0]!)
  expect(r1! > g1! && r1! > b1!).toBe(true)
  const [r2, g2, b2] = rgb(colours.at(-1)!)
  expect(b2! > r2! && b2! > g2!).toBe(true)
  await ui.unmount()
})

// ---- heights -----------------------------------------------------------------------------

test('80 ledger rows at 44 columns: the tab row stays the last content row', async ($, on) => {
  const ui = await mount($, on, { board: FIX.board, agents: FIX.agents, lists: FULL.lists }, 44, 30)
  await ui.press({ key: 'tab-ledger' })
  const lines = await drawn(ui, 44, 30)
  expect(lines.length).toBe(30)
  expect(lines.at(-1)!.trim()).toBe('')
  expect(lines.at(-2)).toContain('[Ledger]')
  expect(lines.at(-2)).toContain('Questions')
  expect(lines.join('\n')).toContain('1-22 of 80')
  await ui.unmount()
})

test('no view is taller than the pane; short panes give up the blank rows first', async ($, on) => {
  const views: [string, unknown][] = [
    ...TAB_IDS.map(t => [t, { sel: {}, open: null }] as [string, unknown]),
    ['projects', open('projects', 'docs-site')],
    ['projects', open('projects', 'notes-cli')],
    ['projects', open('projects', `${SHOP}/agent-builder`)],
    ['queue', open('queue', queueId(2))],
  ]
  let at = views[0]!
  on('state.get', ((_: any, e: any, next: any) => {
    // shop-api's agents are open throughout, so the expanded group is measured too
    const value = e.key === 'tab' ? at[0] : e.key === 'nav' ? at[1] : e.key === 'expanded' ? ['proj:shop-api'] : (FULL as any)[e.key]
    return value === undefined ? next(e) : { value: { value: { shape: SHAPES[e.key], value }, version: 1 } }
  }) as any)
  for (const view of views) {
    at = view
    const ui = await $.ui.mount({ plugin: 'unigent', component: 'Pane', requestId: 'unigent-live', surface: 'terminal', props: props(44, 30) } as any)
    for (const cols of [30, 44, 70, 100]) {
      for (const rows of [18, 24, 40]) {
        await ui.redraw(props(cols, rows) as any)
        const lines = await drawn(ui, cols, rows)
        expect(lines.length).toBe(rows)
        expect(lastRow(lines)).toContain(cols >= 42 ? 'Questions' : 'Qs')
      }
    }
    await ui.redraw(props(70, 15) as any)
    const short = await drawn(ui, 70, 15)
    if (view[1] && !(view[1] as any).open) {
      expect(short[0]!.trim()).not.toBe('')
      expect(short.at(-1)).toContain('Questions')
    }
    await ui.unmount()
  }
})

test('a question with four options and an approval fits a short pane, tabs included', async ($, on) => {
  const question =
    'This needs your signed approval. How should the sample report treat old rows: (A) keep every one of them in the main table for now, (B) move them to a table of their own at the end, (C) drop them after a year, (D) ask again later?'
  const board = {
    ...FULL.board,
    projects: FULL.board.projects.map((p: any) => (p.name === 'docs-site' ? { ...p, question } : p)),
  }
  const ui = await mount($, on, { ...FULL, board, tab: 'projects', nav: open('projects', 'docs-site') }, 44, 30)
  for (const cols of [42, 44, 70, 100])
    for (const rows of [14, 16, 18, 24, 40]) {
      await ui.redraw(props(cols, rows) as any)
      const lines = await drawn(ui, cols, rows)
      expect(lastRow(lines)).toContain('Qu')
      for (const key of ['optb-docs-site-A', 'optb-docs-site-D', 'ans-docs-site', 'approve-docs-site', 'chat-docs-site'])
        expect(await ui.find({ key })).toBeDefined()
    }
  await ui.unmount()
})

test('the last option ends with its line, not with the text below it', async ($, on) => {
  const question = 'How: (A) count them as broken (B) list them separately\n\nThe report is read by the release checklist'
  expect(optionsOf(question)).toEqual([
    { letter: 'A', label: 'count them as broken' },
    { letter: 'B', label: 'list them separately' },
  ])
  expect(optionsOf(`(A) yes, all (B) ${'no '.repeat(120)}`)[1]!.label.endsWith('…')).toBe(true)
})

test('a banner over a question keeps the tabs in a short pane', async ($, on) => {
  const question = 'Signed approval needed: (A) keep them all, (B) move them out, (C) drop them, (D) ask later?'
  const board = {
    ...FULL.board,
    projects: FULL.board.projects.map((p: any) => (p.name === 'docs-site' ? { ...p, question } : p)),
  }
  const draft = { '#open': FULL.agents[1]!.name }
  const ui = await mount($, on, { ...FULL, board, draft, tab: 'projects', nav: open('projects', 'docs-site') }, 44, 30)
  for (const cols of [42, 56, 70, 100])
    for (const rows of [14, 16, 18, 24, 40]) {
      await ui.redraw(props(cols, rows) as any)
      const lines = render(await ui.drawn(), cols)
      expect(lines.length).toBeLessThanOrEqual(rows)
      expect(lastRow(lines)).toContain('Qu')
      expect(await ui.find({ key: 'open-now' })).toBeDefined()
    }
  await ui.unmount()
})

for (const banner of ['#open', '#switch'])
  test(`the ${banner} banner is a box whose rows are counted exactly`, async ($, on) => {
    const state: Record<string, unknown> = { ...FULL, tab: 'ledger', draft: {} }
    const ui = await mount($, on, state, 70, 30)
    for (const cols of [40, 56, 70, 100]) {
      state.draft = {}
      await ui.redraw(props(cols, 30) as any)
      const without = render(await ui.drawn(), cols).length
      state.draft = { [banner]: FULL.agents[0]!.name }
      await ui.redraw(props(cols, 30) as any)
      const wrapped: string[] = []
      const lines = render(await ui.drawn(), cols, false, wrapped)
      expect(wrapped).toEqual([])
      expect(lines.length).toBe(without)
      expect(lines.join('\n')).toContain('╭')
      expect(lines.find(l => l.trim().endsWith('×'))).toBeDefined()
      expect(lastRow(lines)).toContain(cols >= 42 ? 'Questions' : 'Qs')
    }
    console.log(printFrame(`${banner} banner`, 100, 30, render(await ui.drawn(), 100)))
    await ui.unmount()
  })

test('a question shows names, paths and tables as they were written', async ($, on) => {
  const question = 'Delete `/srv/sample/app/__init__.py`?\n\n| File | Rows |\n|---|---|\n| old.csv | 12 |'
  const board = {
    ...FULL.board,
    projects: FULL.board.projects.map((p: any) => (p.name === 'docs-site' ? { ...p, question } : p)),
  }
  const ui = await mount($, on, { ...FULL, board, tab: 'questions', nav: open('questions', 'docs-site') }, 70, 32)
  const text = (await drawn(ui, 70, 32)).join('\n')
  expect(text).toContain('Delete /srv/sample/app/__init__.py?')
  expect(text).toContain('old.csv · 12')
  await ui.unmount()
})

test('inline placement is not padded out to the pane', async ($, on) => {
  const ui = await mount($, on, { ...FIX, lists: { ledger: [], queue: [] } }, 70, 40, 'inline')
  const lines = await drawn(ui, 70, 40)
  expect(lines.length).toBeLessThan(16)
  await ui.unmount()
})

test('a long question is cut with more, and opens in full', async ($, on) => {
  const ui = await mount($, on, { ...FULL, tab: 'projects', nav: open('projects', 'docs-site') }, 44, 22)
  let text = (await drawn(ui, 44, 22)).join('\n')
  expect(text).toContain('more ▸')
  expect(text).toContain('…')
  expect(text).not.toContain('moves the number it shows.')
  for (const key of ['optb-docs-site-A', 'optb-docs-site-B', 'ans-docs-site', 'chat-docs-site', 'peek-docs-site'])
    expect(await ui.find({ key })).toBeDefined()
  await ui.press({ key: 'more' })
  text = render(await ui.drawn(), 44).join('\n')
  expect(text).toContain('less')
  expect(text).toContain('number it shows.')
  await ui.unmount()
})

test('picking an option fills the answer field', async ($, on) => {
  const ui = await mount($, on, { board: FULL.board, lists: FULL.lists }, 70, 32)
  await ui.press({ key: 'row-docs-site' })
  await ui.press({ key: 'optb-docs-site-B' })
  expect((await ui.find({ key: 'ans-docs-site' }))?.props.value).toBe('B')
  await ui.unmount()
})

test('pause asks twice, and the signed approval copy shows only when asked for', async ($, on) => {
  const approve = {
    ...FULL.board,
    projects: FULL.board.projects.map((p: any) =>
      p.name === 'docs-site' ? { ...p, question: 'This needs your signed approval: unigent approve docs-site.' } : p,
    ),
  }
  const ui = await mount($, on, { board: approve, agents: FULL.agents, lists: FULL.lists }, 70, 32)
  await ui.press({ key: 'row-shop-api' })
  await ui.press({ key: `row-${SHOP}` })
  expect(await ui.find({ key: 'approve-shop-api' })).toBeUndefined()
  await ui.press({ key: 'pause-shop-api' })
  expect((await drawn(ui, 70, 32)).join('\n')).toContain('s: pause now?')
  await ui.press({ key: 'back-list' })
  await ui.press({ key: 'row-docs-site' })
  await ui.press({ key: `row-docs-site/${FULL.agents[1]!.sessionId}` })
  expect((await drawn(ui, 70, 32)).join('\n')).toContain('c: copy approval command')
  await ui.unmount()
})

test('opening a finished project marks it read', async ($, on) => {
  const ui = await mount($, on, { board: FULL.board, agents: FULL.agents, lists: FULL.lists }, 70, 30)
  const bold = async () => JSON.stringify((await ui.find({ key: 'row-notes-cli' }))!).includes('"bold":true,"dimColor":false},"children":["▾ notes-cli') ||
    JSON.stringify((await ui.find({ key: 'row-notes-cli' }))!).includes('"bold":true,"dimColor":false},"children":["▸ notes-cli')
  expect(await bold()).toBe(true)
  // showing its agents is reading it; then move the selection away
  await ui.press({ key: 'row-notes-cli' })
  await ui.press({ key: 'row-shop-api' })
  expect(await bold()).toBe(false)
  await ui.unmount()
})

test('the banner takes rows from the list, not from the tabs', async ($, on) => {
  const state = { ...FULL, tab: 'ledger', draft: { '#open': FULL.agents[0]!.name } }
  const ui = await mount($, on, state, 44, 30)
  const wrapped: string[] = []
  const lines = render(await ui.drawn(), 44, false, wrapped)
  expect(lines.join('\n')).toContain("Open shop-api's chat in this window?")
  expect(lines.length).toBeLessThanOrEqual(30)
  expect(lines.at(-2)).toContain('[Ledger]')
  await ui.unmount()
})

// ---- the peek view -------------------------------------------------------------------------

const shop = FIX.agents[0]!

for (const [title, extra, shows] of [
  [
    'agent view · shop-api, after sending "hello" (70 cols)',
    { sent: { [shop.name]: [{ text: 'hello', at: Date.now() - 3000, status: 'delivered', note: 'live' }] } },
    ['← shop-api', 'done', 'hello', '› message shop-api…', 'chat', '(opens it here · come back with ← then Esc)'],
  ],
  [
    'agent view · shop-api, send failed (70 cols)',
    {
      sent: {
        [shop.name]: [
          { text: 'hello', at: Date.now() - 3000, status: 'failed', note: 'unigent: spawn unigent ENOENT · no session by that id' },
        ],
      },
      draft: { [shop.name]: 'hello' },
    },
    ["can't run unigent", 'retry'],
  ],
] as const) {
  test(title, async ($, on) => {
    const ui = await mount($, on, { board: FIX.board, agents: FIX.agents, streams: FIX.streams, view: shop.name, ...extra }, 70, 40)
    const lines = render(await ui.drawn(), 70)
    console.log(printFrame(title, 70, 40, lines))
    for (const want of shows) expect(lines.join('\n')).toContain(want)
    await ui.unmount()
  })
}

// the terminal engine draws a Button's hotkey as "key:" and an Input's label as "label:", so the panel
// sets no label, keeps no hidden hotkey Button in the header, and boxes the message field
test('peek boxes the message field; no Input labels, no n hotkey, no doubled (o)', async ($, on) => {
  let state: Record<string, unknown> = { board: FULL.board, agents: FULL.agents, streams: FIX.streams, view: shop.name }
  on('state.get', ((_: any, e: any) =>
    e.key in state
      ? { value: { value: { shape: SHAPES[e.key], value: state[e.key] }, version: 1 } }
      : { value: { version: 0 } }) as any,
  )
  const draw = () =>
    $.ui.mount({ plugin: 'unigent', component: 'Pane', requestId: 'unigent-live', surface: 'terminal', props: props(70, 45) } as any)

  let ui = await draw()
  const peek = JSON.stringify(await ui.drawn())
  expect(peek).toContain('"borderStyle":"round","borderColor":"gray","paddingX":1')
  expect(peek).not.toContain('chat (o)')
  expect(peek).not.toContain('"label":"›"')
  await ui.unmount()

  state = { board: FULL.board, agents: FULL.agents }
  ui = await draw()
  const board = JSON.stringify(await ui.drawn())
  expect(board).toContain('▲ 2')
  expect(board).not.toContain('"hotkey":"n"')
  expect(board).not.toContain('"label":"›"')
  // the tabs' letters come from the key hook: a hotkey prop would draw "p: " in front of each
  expect(board).not.toContain('"hotkey"')
  await ui.unmount()
})

// long lines in the peek view open in place and fold back
test('peek: you lines, older results and agent messages expand and fold', async ($, on) => {
  const long = (what: string) => `${what} starts here. ${'and it goes on with more sample words '.repeat(4)}${what} ends here.`
  const rows = [
    { kind: 'you', text: long('Question'), ts: '09:00' },
    { kind: 'text', text: long('Answer'), ts: '09:01' },
    { kind: 'text', text: `Status: done\nSummary: ${long('Older')}`, ts: '09:02' },
    { kind: 'text', text: 'Status: done\nSummary: Newest sample result.', ts: '09:03' },
  ]
  // the fold flags must be real state, so only the other keys are seeded
  const ui = await mount($, on, { board: FIX.board, agents: FIX.agents, streams: { [shop.name]: rows }, view: shop.name }, 70, 45)
  const text = async () => JSON.stringify(await ui.drawn())
  for (const [key, what] of [
    [`you:${shop.name}:0`, 'Question'],
    [`say:${shop.name}:1`, 'Answer'],
    [`old:${shop.name}:2`, 'Older'],
  ] as const) {
    // a Button is keyed after its line: agent messages by position, the others by their fold key
    const at = key.startsWith('say') ? 'a-1' : key
    expect(await text()).toContain('▸')
    expect(await text()).not.toContain(`${what} ends here.`)
    await ui.press({ key: `${at}-b` })
    expect(await text()).toContain('▾ less')
    expect(await text()).toContain(`${what} ends here.`)
    await ui.press({ key: `${at}-h-b` })
    expect(await text()).not.toContain(`${what} ends here.`)
  }
  await ui.unmount()
})

// ---- the view tabs: one row at the bottom ------------------------------------------------

test('view tabs: the default is Projects; a click switches the main area', async ($, on) => {
  const ui = await mount($, on, { board: FULL.board, lists: FULL.lists }, 70, 30)
  let text = (await drawn(ui, 70, 30)).join('\n')
  expect(text).toContain('[Projects]')
  expect(text).toContain('PROJECT')
  expect(text).not.toContain('OUTCOME')

  await ui.press({ key: 'tab-ledger' })
  text = (await drawn(ui, 70, 30)).join('\n')
  expect(text).toContain('[Ledger]')
  expect(text).toContain('OUTCOME')
  expect(text).toContain('dispatched')
  expect(text).not.toContain('NOTE')

  // a click on a tab closes an open detail
  await ui.press({ key: 'tab-projects' })
  await ui.press({ key: 'row-shop-api' })
  expect((await drawn(ui, 70, 30)).join('\n')).toContain('esc back')
  await ui.press({ key: 'tab-queue' })
  text = (await drawn(ui, 70, 30)).join('\n')
  expect(text).toContain('[Queue]')
  expect(text).toContain('REASON')
  expect(text).not.toContain('esc back')
  await ui.unmount()
})

// the minimal board: nothing of the old clutter, and verbs only in a detail
for (const cols of [70, 44]) {
  test(`board has no section headers, open ⤢, hotkey numbers or chat verb on the list (${cols} cols)`, async ($, on) => {
    const ui = await mount($, on, { board: FULL.board, agents: FULL.agents, lists: FULL.lists }, cols)
    const text = (await drawn(ui, cols, 30)).join('\n')
    expect(text).toContain('shop-api')
    for (const gone of ['RUNNING', 'TO REVIEW', 'open ⤢', '[1]', '[2]', 'chat', 'peek']) expect(text).not.toContain(gone)
    for (const key of ['chat-shop-api', 'peek-shop-api', 'chat-docs-site']) expect(await ui.find({ key })).toBeUndefined()
    await ui.unmount()
  })
}

// ---- agents inside Projects --------------------------------------------------------------

const seededAll = { board: FULL.board, agents: FULL.agents, lists: FULL.lists }

test('the tabs are Projects, Ledger, Queue and Questions only', async ($, on) => {
  const ui = await mount($, on, seededAll, 70, 30)
  for (const k of TAB_IDS) expect(await ui.find({ key: `tab-${k}` })).toBeDefined()
  for (const k of ['agents', 'registry']) expect(await ui.find({ key: `tab-${k}` })).toBeUndefined()
  await ui.unmount()
})

test('a tab saved by an earlier version falls back to Projects', async ($, on) => {
  const ui = await mount($, on, { ...seededAll, tab: 'registry' }, 70, 30)
  expect((await drawn(ui, 70, 30)).join('\n')).toContain('[Projects]')
  await ui.unmount()
})

test('projects are collapsed by default and say what runs, not the level', async ($, on) => {
  const ui = await mount($, on, seededAll, 70, 30)
  const lines = await drawn(ui, 70, 30)
  console.log(printFrame('projects collapsed (70 cols)', 70, 30, lines))
  const shop = lines.find(l => l.includes('shop-api'))!
  expect(shop).toContain('▸ shop-api')
  expect(shop).toContain('◆ Claude Code')
  expect(shop).toContain('1 working')
  expect(lines.join('\n')).not.toMatch(/\bL[0-3]\b/)
  expect(lines.join('\n')).not.toContain('builder')
  await ui.unmount()
})

test('a press expands a project into its agents and a second press folds it', async ($, on) => {
  const ui = await mount($, on, seededAll, 70, 30)
  await ui.press({ key: 'row-shop-api' })
  const lines = await drawn(ui, 70, 30)
  console.log(printFrame('projects expanded (70 cols)', 70, 30, lines))
  const at = lines.findIndex(l => l.includes('▾ shop-api'))
  const [task, lead, designer, builder, verifier] = lines.slice(at + 1, at + 6)
  expect(task).toMatch(/^ {5}└─ ● ▾ Make the… +working +◆ Claude Code +2 working/)
  expect(lead).toMatch(/● +lead +working/)
  expect(designer).toMatch(/✓ +designer +done/)
  expect(builder).toMatch(/● +builder +working/)
  expect(verifier).toMatch(/· +verifier +idle/)
  // a tree two deep: the task under the project, its agents under it, and the other columns stay put
  for (const l of [lead, designer, builder]) expect(l).toMatch(/^ {11}├─ [●✓·] /)
  expect(verifier).toMatch(/^ {11}└─ · /)
  const head = lines[at]!
  expect(lead!.indexOf('working')).toBe(head.indexOf('running'))
  for (const l of [task!, lead!, designer!, builder!, verifier!]) expect(cells(l)).toBe(cells(head))
  await ui.press({ key: 'row-shop-api' })
  const folded = (await drawn(ui, 70, 30)).join('\n')
  expect(folded).toContain('▸ shop-api')
  expect(folded).not.toContain('builder')
  await ui.unmount()
})

test('an agent row opens its detail: the lead has the project view, a helper its own', async ($, on) => {
  const ui = await mount($, on, seededAll, 70, 40)
  await ui.press({ key: 'row-shop-api' })
  await ui.press({ key: `row-${SHOP}` })
  let text = (await drawn(ui, 70, 40)).join('\n')
  for (const want of ['← shop-api', 'NOW', 'BRANCH', 'BASE', 'o: chat', 'v: peek', 's: pause']) expect(text).toContain(want)
  await ui.press({ key: 'back-list' })
  await ui.press({ key: `row-${SHOP}/agent-builder` })
  text = (await drawn(ui, 70, 40)).join('\n')
  for (const want of ['builder · working', 'TASK GIVEN', 'Add the index and its sample test', 'o: chat', 'v: peek']) expect(text).toContain(want)
  await ui.press({ key: 'back-list' })
  expect((await drawn(ui, 70, 40)).join('\n')).toContain('builder')
  await ui.unmount()
})

test('one session is one child row; another open session never changes the project state', async ($, on) => {
  const other = { ...FULL.agents[2]!, sessionId: 'eeee5555', name: 'session eeee5555', project: 'mobile-app', role: 'session', state: 'working', level: '' }
  const ui = await mount($, on, { ...seededAll, agents: [...FULL.agents, other] }, 70, 30)
  await ui.press({ key: 'row-mobile-app' })
  const lines = await drawn(ui, 70, 30)
  const at = lines.findIndex(l => l.includes('▾ mobile-app'))
  expect(lines[at]).toMatch(/▾ mobile-app +done +◆ Claude Code +1 working/)
  expect(lines[at + 1]).toMatch(/● +session +working/)
  // no task session here, so the session's detail carries the project's facts
  await ui.press({ key: 'row-mobile-app/eeee5555' })
  const text = (await drawn(ui, 70, 30)).join('\n')
  for (const want of ['session · working', 'PROJECT SUMMARY', 'Added a dark theme.']) expect(text).toContain(want)
  expect(await ui.find({ key: 'ans-mobile-app' })).toBeUndefined()
  await ui.unmount()
})

test('a project with no sessions does not expand: its row opens the detail', async ($, on) => {
  const ui = await mount($, on, seededAll, 70, 30)
  expect((await drawn(ui, 70, 30)).find(l => l.includes('toy-game'))).not.toContain('▸')
  await ui.press({ key: 'row-toy-game' })
  const text = (await drawn(ui, 70, 30)).join('\n')
  expect(text).toContain('← toy-game')
  expect(text).toContain('esc back')
  await ui.unmount()
})

test('an expanded group at 44 columns does not wrap or push the tab row off', async ($, on) => {
  const ui = await mount($, on, seededAll, 44, 15)
  await ui.press({ key: 'row-docs-site' })
  await ui.press({ key: 'row-shop-api' })
  await ui.press({ key: 'row-shop-api' })
  await ui.press({ key: 'row-shop-api' })
  const lines = await drawn(ui, 44, 15)
  console.log(printFrame('projects expanded (44 cols)', 44, 15, lines))
  expect(lines.length).toBe(15)
  expect(lines.join('\n')).toContain('├─ ● builder')
  expect(lines.join('\n')).toContain('◆ Claude Code')
  expect(lastRow(lines)).toContain('Questions')
  await ui.unmount()
})

// ---- the highlight's colours -------------------------------------------------------------

/** WCAG relative luminance; fails on anything but #rrggbb, since a theme's named colour can be light. */
function luminance(hex: unknown): number {
  expect(hex).toMatch(/^#[0-9a-f]{6}$/i)
  const [r, g, b] = [1, 3, 5].map(i => {
    const c = parseInt((hex as string).slice(i, i + 2), 16) / 255
    return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
  })
  return 0.2126 * r! + 0.7152 * g! + 0.0722 * b!
}

/** Every Text under a node, outermost only: that one styles its strings. */
const texts = (n: any): any[] => (n?.type === 'Text' ? [n] : (n?.children ?? []).flatMap(texts))

test('the highlight is dark and every colour on it reads at 4.5:1 or better', async ($, on) => {
  let at: [string, string] = ['projects', 'docs-site']
  on('state.get', ((_: any, e: any, next: any) => {
    const value =
      e.key === 'tab' ? at[0]
      : e.key === 'nav' ? { sel: { [at[0]]: { id: at[1], index: 0 } }, open: null }
      : e.key === 'expanded' ? ['proj:shop-api']
      : (FULL as any)[e.key]
    return value === undefined ? next(e) : { value: { value: { shape: SHAPES[e.key], value }, version: 1 } }
  }) as any)
  // waiting, failed, running, done and stopped projects, tree rows, and ledger events of every colour
  const rows: [string, string][] = [
    ['projects', 'shop-api/task:20260101-0900-sample-task'],
    ...['docs-site', 'storefront-checkout-service-rewrite', 'shop-api', 'notes-cli', 'toy-game', SHOP].map(id => ['projects', id] as [string, string]),
    ...['designer', 'builder', 'verifier'].map(r => ['projects', `${SHOP}/agent-${r}`] as [string, string]),
    ...[0, 1, 3, 4, 6, 7].map(i => ['ledger', ledgerId(i)] as [string, string]),
  ]
  const seen = new Set<string>()
  const check = (nodes: any[]) => {
    expect(nodes.length).toBeGreaterThan(0)
    for (const t of nodes) {
      const bg = luminance(t.props.backgroundColor)
      // dark: neither white nor light grey
      expect(bg).toBeLessThan(0.05)
      expect(t.props.dimColor).toBeFalsy()
      expect((luminance(t.props.color) + 0.05) / (bg + 0.05)).toBeGreaterThanOrEqual(4.5)
      seen.add(t.props.color)
    }
  }
  for (const row of rows) {
    at = row
    const ui = await $.ui.mount({ plugin: 'unigent', component: 'Pane', requestId: 'unigent-live', surface: 'terminal', props: props(70, 30) } as any)
    const lit: any[] = []
    const walk = (n: any) => {
      if (n?.type === 'Box' && n.props?.backgroundColor) lit.push(n)
      for (const c of n?.children ?? []) walk(c)
    }
    walk(await ui.drawn())
    expect(lit.length).toBe(1)
    expect(luminance(lit[0].props.backgroundColor)).toBeLessThan(0.05)
    check(texts(lit[0]))
    check(texts(await ui.find({ key: `tab-${row[0]}` })))
    await ui.unmount()
  }
  // the white text and all five status colours were measured
  expect(seen.size).toBe(7)
})

// ---- project, task, agents -----------------------------------------------------------------

const TWO = (() => {
  const lead = FULL.agents[0]!
  const helper = (id: string, role: string, what: string, state: string) => ({ id, role, what, state, startedAt: lead.startedAt, lastAt: lead.lastAt })
  const projects = FULL.board.projects.map(p => (p.name === 'shop-api' ? { ...p, taskId: '20260101-0900-research-attack-visuals' } : p))
  return {
    ...FULL,
    board: { ...FULL.board, projects },
    agents: [
      {
        ...lead,
        name: 'shop-api-20260101-0900-research-attack-visuals-L3',
        taskId: '20260101-0900-research-attack-visuals',
        goal: 'Plan the attack visuals for the story cards of the sample game.',
        said: 'Building the story cards now.',
        last: "Bash · sed '' 's/a/b/'",
        helpers: [helper('agent-r', 'researcher', 'Research attack-visual options', 'done')],
      },
      {
        ...lead,
        id: 'dddd4444',
        sessionId: 'dddd4444-0000-4000-8000-000000000000',
        name: 'shop-api-20260101-0700-release-the-plugin-as-0-L3',
        taskId: '20260101-0700-release-the-plugin-as-0',
        goal: 'Release 0.3.4 of the sample plugin.',
        said: 'git check-ignore .env.local',
        last: 'Bash · git check-ignore .env.local',
        state: 'blocked',
        isCurrent: false,
        resultStatus: 'done',
        resultSummary: 'Released 0.3.4.',
        helpers: [helper('agent-v', 'verifier', 'Critique the rendered frames', 'done')],
      },
    ],
  }
})()
const FIRST = 'shop-api/task:20260101-0900-research-attack-visuals'
const SECOND = 'shop-api/task:20260101-0700-release-the-plugin-as-0'

test('two tasks of one project are two groups, and a helper is only under its own', async ($, on) => {
  const ui = await mount($, on, TWO, 70, 30)
  await ui.press({ key: 'row-shop-api' })
  let lines = await drawn(ui, 70, 30)
  console.log(printFrame('two tasks, one open and one closed (70 cols)', 70, 30, lines))
  const at = lines.findIndex(l => l.includes('▾ shop-api'))
  expect(lines[at]).toContain('1 working')
  expect(lines[at + 1]).toMatch(/├─ ● ▾ Plan the… +working +◆ Claude Code +1 working/)
  expect(lines[at + 2]).toMatch(/│ {5}├─ ● lead +working +◆ Claude Code +Building…/)
  expect(lines[at + 3]).toMatch(/│ {5}└─ ✓ researcher +done +◆ Claude Code +Research…/)
  expect(lines[at + 4]).toMatch(/└─ ✓ ▸ Release 0\.3\.4 +done +◆ Claude Code +2 agents/)
  expect(lines.join('\n')).not.toContain('verifier')

  await ui.press({ key: `row-${SECOND}` })
  lines = await drawn(ui, 70, 30)
  const second = lines.findIndex(l => l.includes('▾ Release'))
  expect(lines.slice(at, second).join('\n')).not.toContain('verifier')
  expect(lines[second + 1]).toMatch(/├─ ✓ lead +done +◆ Claude Code +Released…/)
  expect(lines[second + 2]).toMatch(/└─ ✓ verifier +done +◆ Claude Code +Critique…/)
  const all = lines.join('\n')
  for (const raw of ["sed ''", 'git check-ignore', 'research attack', 'release the plugin']) expect(all).not.toContain(raw)
  await ui.unmount()
})

test('a helper from a session\'s earlier task stays under that task', async ($, on) => {
  const [first] = TWO.agents
  const moved = { ...first!, helpers: [...first!.helpers, { ...first!.helpers[0]!, id: 'agent-old', role: 'designer', taskId: '20260101-0600-dark-theme', goal: 'Add a dark theme.' }] }
  const ui = await mount($, on, { ...TWO, agents: [moved] }, 70, 30)
  await ui.press({ key: 'row-shop-api' })
  await ui.press({ key: 'row-shop-api/task:20260101-0600-dark-theme' })
  const lines = await drawn(ui, 70, 30)
  const old = lines.findIndex(l => l.includes('▾ Add a dark'))
  expect(lines[old + 1]).toContain('designer')
  expect(lines.slice(0, old).join('\n')).not.toContain('designer')
  await ui.unmount()
})

test('three levels open at 44 columns: no wrap, whole-word titles, the tab row at the bottom', async ($, on) => {
  const ui = await mount($, on, { ...TWO, expanded: ['proj:shop-api', `task+:${SECOND}`] }, 44, 20)
  const lines = await drawn(ui, 44, 20)
  console.log(printFrame('three levels open (44 cols)', 44, 20, lines))
  const all = lines.join('\n')
  for (const want of ['▾ Plan the…', '▾ Release…', 'researcher', 'verifier']) expect(all).toContain(want)
  expect(lines.length).toBe(20)
  expect(lastRow(lines)).toContain('Questions')
  expect(all).toContain('◆ Claude Code')
  await ui.unmount()
})

test('a selected task row offers to close its agents, one question each', async ($, on) => {
  const ran: string[][] = []
  on('process.run', (_: any, e: any) => {
    const argv: string[] = [...e.argv]
    const list = argv.includes('--list')
    if (argv.includes('close') && !list) ran.push(argv.slice(argv.indexOf('close')))
    return { value: { exitCode: 0, stdout: list ? 'dddd4444\tyes\tyes\t\naaaa1111\tno\tno\tit is working\n' : '', stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
  })
  on('ui.toast', () => ({ value: undefined }))
  on('ui.status', () => ({ value: undefined }))
  const store: Record<string, { value: unknown; version: number }> = {}
  const seed = (key: string, value: unknown) =>
    (store[key] = { value: { shape: SHAPES[key], value }, version: (store[key]?.version ?? 0) + 1 })
  for (const [k, v] of Object.entries(TWO)) seed(k, v)
  seed('expanded', ['proj:shop-api'])
  seed('nav', { sel: { projects: { id: SECOND, index: 0 } }, open: null })
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('state.get', ((_: any, e: any) => ({ value: store[e.key] ?? { version: 0 } })) as any)
  on('state.set', ((_: any, e: any) => {
    const version = (store[e.key]?.version ?? 0) + 1
    // the stubbed `claude agents` lists nothing: the seeded sessions stay
    store[e.key] = { value: e.key === 'agents' ? store[e.key]!.value : e.value, version }
    return { value: { isSet: true, version } }
  }) as any)
  const ui = await $.ui.mount({ plugin: 'unigent', component: 'Pane', requestId: 'unigent-live', surface: 'terminal', props: props(70, 30) } as any)
  let draws = 0
  const seen = async () => {
    await ui.redraw({ ...props(70, 30), title: `again ${draws++}` } as any)
    return (await drawn(ui, 70, 30)).join('\n')
  }
  expect(await seen()).toContain('x: close all agents of this task')
  await ui.press({ key: 'close-task' })
  let text = await seen()
  expect(text).toContain('Close lead of Release 0.3.4?')
  expect(ran).toEqual([])
  await ui.press({ key: 'yes-dddd4444' })
  expect(ran).toEqual([['close', 'shop-api', 'dddd4444']])

  // a working session is never asked about: the task says why it stays
  await ui.press({ key: 'back-list' })
  // the next drawing is raised by the press that moves the selection
  seed('nav', { sel: { projects: { id: FIRST, index: 0 } }, open: null })
  await seen()
  await ui.press({ key: 'close-task' })
  text = await seen()
  expect(text).toContain('Stays open: lead, it is working')
  expect(ran.length).toBe(1)

  // at 44 columns the footer is shorter and still one row
  await ui.press({ key: 'back-list' })
  await ui.redraw({ ...props(44, 20), title: 'narrow' } as any)
  const narrow = await drawn(ui, 44, 20)
  expect(narrow.join('\n')).toContain('x: close task')
  expect(lastRow(narrow)).toContain('Questions')
  await ui.unmount()
})

// ---- the tool column ----------------------------------------------------------------------

const toolled = () => {
  const [a, b, c] = FULL.board.projects
  return {
    ...seededAll,
    board: { ...FULL.board, projects: [{ ...a!, tool: 'agy' }, { ...b!, tool: 'some-future-tool' }, { ...c!, tool: '-' }] },
    agents: [],
  }
}

for (const cols of [100, 70, 44, 32]) {
  test(`every row names its tool, counted above the list, nothing wraps (${cols} cols)`, async ($, on) => {
    const ui = await mount($, on, toolled(), cols, 30)
    const lines = await drawn(ui, cols, 30)
    console.log(printFrame(`tools (${cols} cols)`, cols, 30, lines))
    const text = lines.join('\n')
    for (const l of lines) expect(cells(l)).toBeLessThanOrEqual(cols)
    for (const want of ['◆ Claude Code 1', '↑ Antigravity 1', '? some-future-tool 1']) expect(text).toContain(want)
    const rows = lines.filter(l => /[◆↑?] /.test(l) && /\d[mhd]\b|shop-|docs-|notes-|stor/.test(l) && !/ 1( |$)/.test(l))
    expect(rows.length).toBe(3)
    // a full name where there is room for it, else the mark that the count line names
    if (cols >= 40) for (const want of [/↑ Antigravity +/, /\? some-future/, /◆ Claude Code +/]) expect(rows.some(l => want.test(l))).toBe(true)
    else for (const mark of ['↑', '?', '◆']) expect(rows.some(l => l.includes(` ${mark} `))).toBe(true)
    if (cols >= 84) expect(text).toContain('LEVEL')
    await ui.unmount()
  })
}
