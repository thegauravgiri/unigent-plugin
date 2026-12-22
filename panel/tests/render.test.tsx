// Draws the panel through the real engine with seeded state and prints an ASCII
// approximation of each view, so the layout can be read and critiqued. The fixtures are invented.
// Run: claude plugin test . from the plugin root   (output lines start with "FRAME|")
import { expect, test } from 'claude-code/testing'

import { FIX } from './fixtures'

declare const console: { log: (s: string) => void }

const SHAPES: Record<string, string> = {
  board: 'board-5',
  expanded: 'expanded-1',
  agents: 'agents-4',
  streams: 'streams-2',
  sent: 'sent-2',
  openPanes: 'open-1',
  view: 'view-1',
  draft: 'draft-1',
  tab: 'tab-1',
  lists: 'lists-1',
}

// ---- a rough terminal renderer for the drawn tree ----------------------------

type El = { type: string; props?: any; children?: any[] }

const STYLE = (p: any): string => {
  const t: string[] = []
  if (p?.color) t.push(p.color)
  if (p?.bold) t.push('b')
  if (p?.dimColor) t.push('dim')
  return t.length ? `‹${t.join(',')}›` : ''
}

function textOf(n: any, annotate: boolean): string {
  if (n == null || n === false) return ''
  if (typeof n === 'string' || typeof n === 'number') return String(n)
  const kids = (n.children ?? []).map((c: any) => textOf(c, annotate)).join('')
  if (n.type === 'Text' && annotate) {
    const s = STYLE(n.props)
    return s ? `${s}${kids}` : kids
  }
  return kids
}

function wrap(s: string, w: number, mode: string | undefined): string[] {
  if (w <= 0) return [s]
  const chars = [...s]
  if (chars.length <= w) return [s]
  if (mode === 'truncate-end') return [chars.slice(0, w - 1).join('') + '…']
  const out: string[] = []
  let line = ''
  for (const word of s.split(' ')) {
    const cand = line ? line + ' ' + word : word
    if ([...cand].length > w && line) {
      out.push(line)
      line = word
    } else line = cand
    while ([...line].length > w) {
      out.push([...line].slice(0, w).join(''))
      line = [...line].slice(w).join('')
    }
  }
  if (line) out.push(line)
  return out
}

function render(n: any, w: number, annotate: boolean): string[] {
  if (n == null || n === false || n === true) return []
  if (typeof n === 'string' || typeof n === 'number') return wrap(String(n), w, undefined)
  const el = n as El
  const p = el.props ?? {}
  const kids = (el.children ?? []).filter((c: any) => c != null && c !== false && c !== true)
  if (el.type === 'Text') return wrap(textOf(el, annotate), w, p.wrap)
  if (el.type === 'Markdown')
    return String(p.text ?? '')
      .split('\n')
      .flatMap(l => wrap((annotate ? '‹md›' : '') + l.replace(/\*\*(.+?)\*\*/g, '$1').replace(/`([^`]+)`/g, '$1').replace(/^- /, '• '), w, undefined))
  if (el.type === 'Progress') return wrap(`◐ ${p.label ?? ''}`, w, 'truncate-end')
  if (el.type === 'Button') {
    const inner = kids.length ? kids.map((k: any) => render(k, 10000, annotate).join(' ')).join('') : p.label || ''
    if (p.plain) return wrap((annotate ? '⟨btn⟩' : '') + inner, w, undefined)
    return [`[ ${inner} ]`]
  }
  if (el.type === 'Input') {
    const ph = p.placeholder ?? ''
    return [`${p.label ?? ''} ${p.value ? p.value : (annotate ? '‹dim›' : '') + ph}`]
  }
  if (el.type === 'Box') {
    const ml = p.marginLeft ?? 0
    const padX = p.paddingX ?? 0
    const border = !!p.borderStyle
    const inner = w - ml - (border ? 2 : 0) - padX * 2
    let body: string[] = []
    const col = p.flexDirection === 'column'
    if (col) {
      kids.forEach((k: any, i: number) => {
        if (i > 0 && p.gap) for (let g = 0; g < p.gap; g++) body.push('')
        const kp = (k as El)?.props ?? {}
        for (let m = 0; m < (kp.marginTop ?? 0); m++) body.push('')
        body.push(...render(k, inner, annotate))
        for (let m = 0; m < (kp.marginBottom ?? 0); m++) body.push('')
      })
    } else {
      // row: lay children side by side on one logical line, then wrap
      const sep = ' '.repeat(p.gap ?? 0)
      const colIdx = kids.findIndex((k: any) => k?.type === 'Box' && (k.props?.flexDirection === 'column' || k.props?.width))
      if (colIdx > 0) {
        const pre = kids.slice(0, colIdx).map((k: any) => render(k, 10000, annotate).join(' ')).join(sep)
        const plen = [...pre.replace(/‹[^›]*›|⟨btn⟩/g, '')].length
        const sub = render(kids[colIdx], Math.max(4, inner - plen), annotate)
        body = sub.map((l, i) => (i === 0 ? pre : ' '.repeat(plen)) + l)
      } else {
        const parts = kids.map((k: any) => render(k, 10000, annotate).join(' '))
        body = wrap(parts.join(sep), inner, undefined)
      }
    }
    if (border) {
      const bw = Math.max(...body.map(l => [...l].length), 0) + padX * 2
      const top = `╭${'─'.repeat(Math.min(bw, w - ml - 2))}╮`
      const bot = `╰${'─'.repeat(Math.min(bw, w - ml - 2))}╯`
      body = [top, ...body.map(l => `│${' '.repeat(padX)}${l}`), bot]
    }
    return body.map(l => ' '.repeat(ml) + l)
  }
  return kids.flatMap((k: any) => render(k, w, annotate))
}

// ---- scenarios -------------------------------------------------------------------

type Scene = { title: string; cols: number; rows: number; state: Record<string, unknown> }

const shop = FIX.agents[0]!
const withWaiting = {
  ...FIX.board,
  projects: FIX.board.projects.map((p: any) =>
    p.name === 'docs-site'
      ? {
          ...p,
          status: 'needs-input',
          question:
            'The sample report lists the top 10 rows. Should totals count all rows (A) or only the 10 shown (B)?',
        }
      : p.name === 'shop-api'
        ? { ...p, status: 'working', resultAt: Date.now() - 3 * 3600 * 1000 }
        : p,
  ),
}
const agentsWaiting = FIX.agents.map((a: any) =>
  a.project === 'docs-site'
    ? { ...a, regStatus: 'needs-input' }
    : { ...a, state: 'working', regStatus: 'working', last: 'Bash · Time the test query again' },
)

const SCENES: (Scene & { shows: string[] })[] = [
  { title: 'board · docked (70 cols)', cols: 70, rows: 45, state: { board: FIX.board, agents: FIX.agents }, shows: ['shop-api', 'Review the branch and push it.', '3 idle ▸'] },
  {
    title: 'board · one agent working + one waiting for you (70 cols)',
    cols: 70,
    rows: 45,
    state: { board: withWaiting, agents: agentsWaiting },
    shows: ['▲ 1', 'Should totals', 'totals count all rows', '● shop-api', '2 idle ▸'],
  },
  {
    title: 'board · shop-api expanded (70 cols)',
    cols: 70,
    rows: 45,
    state: { board: FIX.board, agents: FIX.agents, expanded: ['shop-api'] },
    shows: ['Next: Review the branch', 'feature/faster-search', 'chat', 'peek'],
  },
  {
    title: 'board · idle unfolded (70 cols)',
    cols: 70,
    rows: 45,
    state: { board: FIX.board, agents: FIX.agents, expanded: ['#idle'] },
    shows: ['3 idle ▾', 'docs-site', 'toy-game', 'old-prototype', '3 tasks today', 'cleanup'],
  },
  {
    title: 'board · narrow (44 cols, inline)',
    cols: 44,
    rows: 30,
    state: { board: withWaiting, agents: agentsWaiting },
    shows: ['▲ 1', 'docs-site', 'Should totals'],
  },
  {
    title: 'agent view · shop-api, after sending "hello" (70 cols)',
    cols: 70,
    rows: 40,
    state: {
      board: FIX.board,
      agents: FIX.agents,
      streams: FIX.streams,
      view: shop.name,
      sent: { [shop.name]: [{ text: 'hello', at: Date.now() - 3000, status: 'delivered', note: 'live' }] },
    },
    shows: ['← shop-api', 'done', 'hello', '› message shop-api…', 'chat', '(opens it here · come back with ← then Esc)'],
  },
  {
    title: 'agent view · shop-api, send failed (70 cols)',
    cols: 70,
    rows: 40,
    state: {
      board: FIX.board,
      agents: FIX.agents,
      streams: FIX.streams,
      view: shop.name,
      sent: {
        [shop.name]: [
          { text: 'hello', at: Date.now() - 3000, status: 'failed', note: 'unigent: spawn unigent ENOENT · no session by that id' },
        ],
      },
      draft: { [shop.name]: 'hello' },
    },
    shows: ["can't run unigent", 'retry'],
  },
]

for (const sc of SCENES) {
  test(sc.title, async ($, on) => {
    on('ui.open', () => ({ value: { isPlaced: true } }))
    on('state.get', ((_: any, e: any) =>
      e.key in sc.state
        ? { value: { value: { shape: SHAPES[e.key], value: sc.state[e.key] }, version: 1 } }
        : { value: { version: 0 } }) as any,
    )
    const ui = await $.ui.mount({
      plugin: 'unigent',
      component: 'Pane',
      requestId: 'unigent-board',
      surface: 'terminal',
      props: {
        title: 'unigent',
        isFocused: true,
        bodyColumns: sc.cols,
        placement: 'dock',
        scroll: { offset: 0, bodyRows: sc.rows },
        view: {},
      },
    } as any)
    const tree = await ui.drawn()
    const plain = render(tree, sc.cols, false)
    const styled = render(tree, sc.cols, true)
    const out = [`FRAME|===== ${sc.title} · ${plain.length} rows (viewport ${sc.rows}) =====`]
    out.push(`FRAME|┌${'─'.repeat(sc.cols)}┐`)
    for (const l of plain) out.push(`FRAME|│${l}${' '.repeat(Math.max(0, sc.cols - [...l].length))}│`)
    out.push(`FRAME|└${'─'.repeat(sc.cols)}┘`)
    out.push(`FRAME|----- same, with style marks ‹color,b,dim› and ⟨btn⟩ for plain buttons -----`)
    for (const l of styled) out.push(`FRAME|${l}`)
    console.log(out.join('\n'))
    for (const want of sc.shows) expect(plain.join('\n')).toContain(want)
    await ui.unmount()
  })
}

// the minimal board: nothing of the old clutter, and verbs only on an expanded row
for (const cols of [70, 44]) {
  test(`board has no section headers, open ⤢, hotkey numbers or collapsed chat verb (${cols} cols)`, async ($, on) => {
    const state: Record<string, unknown> = { board: withWaiting, agents: agentsWaiting }
    on('state.get', ((_: any, e: any) =>
      e.key in state
        ? { value: { value: { shape: SHAPES[e.key], value: state[e.key] }, version: 1 } }
        : { value: { version: 0 } }) as any,
    )
    const ui = await $.ui.mount({
      plugin: 'unigent',
      component: 'Pane',
      requestId: 'unigent-board',
      surface: 'terminal',
      props: { title: 'unigent', isFocused: true, bodyColumns: cols, placement: 'dock', scroll: { offset: 0, bodyRows: 45 }, view: {} },
    } as any)
    const text = render(await ui.drawn(), cols, false).join('\n')
    expect(text).toContain('shop-api')
    for (const gone of ['RUNNING', 'TO REVIEW', 'open ⤢', '[1]', '[2]', 'chat', 'peek']) expect(text).not.toContain(gone)
    for (const key of ['chat-shop-api', 'peek-shop-api', 'chat-docs-site']) expect(await ui.find({ key })).toBeUndefined()
    await ui.unmount()
  })
}

// the terminal engine draws a Button's hotkey as "key:" and an Input's label as "label:", so the panel
// sets no label, keeps no hidden hotkey Button in the header, and boxes the message field
test('peek boxes the message field; no Input labels, no n hotkey, no doubled (o)', async ($, on) => {
  const boxed: Record<string, unknown> = { board: withWaiting, agents: agentsWaiting, streams: FIX.streams }
  let state: Record<string, unknown> = { ...boxed, view: shop.name }
  on('state.get', ((_: any, e: any) =>
    e.key in state
      ? { value: { value: { shape: SHAPES[e.key], value: state[e.key] }, version: 1 } }
      : { value: { version: 0 } }) as any,
  )
  const open = () =>
    $.ui.mount({
      plugin: 'unigent',
      component: 'Pane',
      requestId: 'unigent-board',
      surface: 'terminal',
      props: { title: 'unigent', isFocused: true, bodyColumns: 70, placement: 'dock', scroll: { offset: 0, bodyRows: 45 }, view: {} },
    } as any)

  let ui = await open()
  const peek = JSON.stringify(await ui.drawn())
  expect(peek).toContain('"borderStyle":"round","borderColor":"gray","paddingX":1')
  expect(peek).not.toContain('chat (o)')
  expect(peek).not.toContain('"label":"›"')
  await ui.unmount()

  state = boxed
  ui = await open()
  const board = JSON.stringify(await ui.drawn())
  expect(board).toContain('▲ 1')
  expect(board).not.toContain('"hotkey":"n"')
  expect(board).not.toContain('"label":"›"')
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
  const state: Record<string, unknown> = { board: FIX.board, agents: FIX.agents, streams: { [shop.name]: rows }, view: shop.name }
  // the fold flags must be real state, so only the other keys are seeded
  on('state.get', ((_: any, e: any, next: any) =>
    e.key in state ? { value: { value: { shape: SHAPES[e.key], value: state[e.key] }, version: 1 } } : next(e)) as any,
  )
  const ui = await $.ui.mount({
    plugin: 'unigent',
    component: 'Pane',
    requestId: 'unigent-board',
    surface: 'terminal',
    props: { title: 'unigent', isFocused: true, bodyColumns: 70, placement: 'dock', scroll: { offset: 0, bodyRows: 45 }, view: {} },
  } as any)
  const text = async () => JSON.stringify(await ui.drawn())
  for (const [key, what] of [
    [`you:${shop.name}:0`, 'Question'],
    [`say:${shop.name}:1`, 'Answer'],
    [`old:${shop.name}:2`, 'Older'],
  ] as const) {
    // a Button is keyed after its line: agent messages by position, the others by their fold key
    const at = key.startsWith('say') ? 'a-1' : key
    const shut = `${at}-b`
    const open = `${at}-h-b`
    expect(await text()).toContain('▸')
    expect(await text()).not.toContain(`${what} ends here.`)
    await ui.press({ key: shut })
    expect(await text()).toContain('▾ less')
    expect(await text()).toContain(`${what} ends here.`)
    await ui.press({ key: open })
    expect(await text()).not.toContain(`${what} ends here.`)
  }
  await ui.unmount()
})

// ---- the view tabs: one row at the bottom, switched by click or key ---------------------

const ledgerRows = (n: number) =>
  Array.from({ length: n }, (_, i) => [
    '2026-12-22',
    `16:${String(10 + (i % 50)).padStart(2, '0')}`,
    `20261222-16${i}-sample-task`,
    i % 2 ? 'shop-api' : 'docs-site',
    'L1',
    'sample-model',
    'dispatched',
    'ok',
  ])

// seeded keys are served from the test; the rest (such as the tab, once pressed) go to the engine's own state
const mountTabs = (on: any, $: any, state: Record<string, unknown>, cols: number, bodyRows = 45) => {
  on('state.get', ((_: any, e: any, next: any) =>
    e.key in state ? { value: { value: { shape: SHAPES[e.key], value: state[e.key] }, version: 1 } } : next(e)) as any)
  return $.ui.mount({
    plugin: 'unigent',
    component: 'Pane',
    requestId: 'unigent-board',
    surface: 'terminal',
    props: { title: 'unigent', isFocused: true, bodyColumns: cols, placement: 'dock', scroll: { offset: 0, bodyRows }, view: {} },
  } as any)
}

test('view tabs: the default is Projects; a click or the key switches the main area', async ($, on) => {
  const state: Record<string, unknown> = {
    board: withWaiting,
    agents: agentsWaiting,
    lists: { ledger: ledgerRows(3), queue: [] },
  }
  const ui = await mountTabs(on, $, state, 70)
  let text = render(await ui.drawn(), 70, false).join('\n')
  expect(text).toContain('[Projects]')
  expect(text).toContain('shop-api')
  expect(text).not.toContain('sample-task')

  await ui.press({ key: 'tab-ledger' })
  text = render(await ui.drawn(), 70, false).join('\n')
  expect(text).toContain('[Ledger]')
  expect(text).toContain('2026-12-22 16:11  shop-api  dispatched  ok')
  expect(text).not.toContain('Time the test query again')
  expect(text).toContain('Projects')

  await ui.press({ key: 'tab-queue' })
  text = render(await ui.drawn(), 70, false).join('\n')
  expect(text).toContain('[Queue]')
  expect(text).toContain('No queued work')

  await ui.press({ key: 'tab-projects' })
  text = render(await ui.drawn(), 70, false).join('\n')
  expect(text).toContain('[Projects]')
  expect(text).toContain('shop-api')
  await ui.unmount()
})

test('view tabs: a long ledger in a narrow 44-column panel keeps the tab row in view and cuts lines', async ($, on) => {
  const ui = await mountTabs(on, $, { board: FIX.board, agents: FIX.agents, lists: { ledger: ledgerRows(80), queue: [] } }, 44, 30)
  await ui.press({ key: 'tab-ledger' })
  const lines = render(await ui.drawn(), 44, false)
  const text = lines.join('\n')
  expect(text).toContain('[Ledger]')
  expect(text).toContain('Proj')
  expect(text).toContain('Qs')
  expect(text).toContain('+68 more')
  for (const l of lines) expect([...l].length).toBeLessThanOrEqual(44)
  await ui.unmount()
})

test('view tabs: the other views say so in one line when they are empty', async ($, on) => {
  const ui = await mountTabs(on, $, { board: { ...FIX.board, projects: [] }, agents: [], lists: { ledger: [], queue: [] } }, 70, 30)
  await ui.press({ key: 'tab-queue' })
  expect(render(await ui.drawn(), 70, false).join('\n')).toContain('No queued work')
  await ui.press({ key: 'tab-questions' })
  expect(render(await ui.drawn(), 70, false).join('\n')).toContain('No questions waiting for you')
  await ui.unmount()
})
