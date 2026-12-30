// The panel's own key, focus and wheel hooks, driven over the real drawing. The test kit cannot raise
// `ui.key`, so the hooks are collected from register() and called with a small `$` that shares one
// state store with the mounted panel. How the live terminal routes keys is not covered here.
import type { EngineInterface } from 'claude-code'
import { expect, test } from 'claude-code/testing'

import { backToBoard, dismiss, register } from '../register'
import { cells, render } from './draw'
import { FULL } from './fixtures'

const SHAPES: Record<string, string> = {
  board: 'board-6',
  agents: 'agents-6',
  lists: 'lists-1',
  expanded: 'expanded-1',
  view: 'view-1',
  draft: 'draft-1',
  nav: 'nav-1',
}

async function panel($: any, on: any, state: Record<string, unknown>, cols = 70, bodyRows = 30) {
  const store = new Map<string, { value?: unknown; version: number }>()
  const seed = (key: string, value: unknown) =>
    store.set(key, { value: { shape: SHAPES[key], value }, version: (store.get(key)?.version ?? 0) + 1 })
  for (const [k, v] of Object.entries(state)) seed(k, v)
  const get = (key: string) => store.get(key) ?? { version: 0 }
  const set = (key: string, value: unknown) => {
    const version = get(key).version + 1
    store.set(key, { value, version })
    return { isSet: true, version }
  }
  on('state.get', (_: any, e: any) => ({ value: get(e.key) }))
  on('state.set', (_: any, e: any) => ({ value: set(e.key, e.value) }))
  on('ui.open', () => ({ value: { isPlaced: true } }))

  const hooks: { event: string; matcher: any; run: any }[] = []
  ;(register as any)((event: string, a: any, b: any) => hooks.push({ event, matcher: b ? a : {}, run: b ?? a }))
  const focused: string[] = []
  const own = {
    state: {
      get: async (ref: any) => get(ref.key),
      set: async (ref: any, value: unknown) => set(ref.key, value),
    },
    ui: {
      open: async () => ({}),
      focus: async (a: any) => {
        focused.push(a.key)
        return {}
      },
    },
  }
  let draws = 0
  const props = () => ({
    title: `unigent ${draws++}`, // changed props make the kit draw again
    isFocused: true,
    bodyColumns: cols,
    placement: 'dock',
    scroll: { offset: 0, bodyRows },
    view: {},
  })
  const ui = await $.ui.mount({ plugin: 'unigent', component: 'Pane', requestId: 'unigent-live', surface: 'terminal', props: props() })
  /** Raise an event at the panel's hook; true when the hook took it. */
  const raise = async (event: string, e: any): Promise<boolean> => {
    const hook = hooks.find(h => h.event === event && (event !== 'ui.key' || h.matcher.key === e.key))
    if (!hook) return false
    let passed = false
    await hook.run(own, { component: 'Pane', requestId: 'unigent-live', ...e }, async () => {
      passed = true
      return {}
    })
    return !passed
  }
  const lines = async () => {
    await ui.redraw(props())
    const wrapped: string[] = []
    const out = render(await ui.drawn(), cols, false, wrapped)
    expect(wrapped).toEqual([])
    expect(out.length).toBeLessThanOrEqual(bodyRows)
    for (const l of out) expect(cells(l)).toBeLessThanOrEqual(cols)
    return out
  }
  const text = async () => (await lines()).join('\n')
  return {
    ui,
    // only the calls the closers make are faked
    own: own as unknown as EngineInterface,
    seed,
    lines,
    text,
    focused,
    key: (key: string, more: object = {}) => raise('ui.key', { key, ...more }),
    focus: (element: string | undefined, kind = 'person') => raise('ui.focus', { element, origin: { kind } }),
    wheel: (by: number) => raise('ui.scroll', { by, offset: 0, origin: { kind: 'person' } }),
    /** the one highlighted row */
    selected: async () => {
      const rows = (await lines()).filter(l => l.includes('▌'))
      expect(rows.length).toBe(1)
      return rows[0]!
    },
  }
}

const seeded = { board: FULL.board, agents: FULL.agents, lists: FULL.lists }
/** without live sessions a project's row opens its detail at once */
const quiet = { board: FULL.board, agents: [], lists: FULL.lists }

test('keys: down, up, j and k move the selection and stop at both ends', async ($, on) => {
  const p = await panel($, on, seeded)
  expect(await p.selected()).toContain('docs-site')
  // at the first row up has nowhere to go: the key goes on and nothing changes
  expect(await p.key('up')).toBe(false)
  expect(await p.selected()).toContain('docs-site')
  expect(await p.key('down')).toBe(true)
  expect(await p.selected()).toContain('storefront')
  expect(await p.key('j')).toBe(true)
  expect(await p.selected()).toContain('shop-api')
  expect(await p.key('k')).toBe(true)
  expect(await p.selected()).toContain('storefront')
  expect(await p.key('up')).toBe(true)
  expect(await p.selected()).toContain('docs-site')
  expect(await p.key('end')).toBe(true)
  expect(await p.selected()).toContain('old-prototype')
  expect(await p.key('down')).toBe(false)
  expect(await p.selected()).toContain('old-prototype')
  expect(await p.key('home')).toBe(true)
  expect(await p.selected()).toContain('docs-site')
  // a chord is never the panel's
  expect(await p.key('j', { ctrl: true })).toBe(false)
  await p.ui.unmount()
})

test('keys: Enter opens the selected row and Esc returns to the same selection, on every tab', async ($, on) => {
  const p = await panel($, on, quiet)
  for (const [letter, shows] of [
    ['p', 'QUESTION'],
    ['l', 'MODEL'],
    ['u', 'BRIEF'],
    ['q', 'failed'],
  ] as const) {
    if (letter !== 'p') expect(await p.key(letter)).toBe(true)
    if (letter !== 'p') await p.key('down')
    const row = await p.selected()
    expect(await p.key('return')).toBe(true)
    const detail = await p.text()
    expect(detail).toContain('esc back')
    expect(detail).toContain(shows)
    expect(detail).not.toContain('▌')
    expect(await p.key('escape')).toBe(true)
    expect(await p.selected()).toBe(row)
    // with no detail open Esc is the engine's again
    expect(await p.key('escape')).toBe(false)
  }
  await p.ui.unmount()
})

test('keys: p l u q switch the tabs, also out of a detail, and each tab keeps its selection', async ($, on) => {
  const p = await panel($, on, seeded)
  await p.key('j')
  for (const [letter, label] of [['l', '[Ledger]'], ['u', '[Queue]'], ['q', '[Questions]'], ['p', '[Projects]']] as const) {
    expect(await p.key(letter)).toBe(true)
    expect(await p.text()).toContain(label)
  }
  expect(await p.selected()).toContain('storefront')
  // the removed tabs' letters are the engine's again
  for (const gone of ['a', 'g']) expect(await p.key(gone)).toBe(false)
  await p.key('return')
  expect(await p.text()).toContain('esc back')
  expect(await p.key('l')).toBe(true)
  expect(await p.text()).toContain('OUTCOME')
  expect(await p.text()).not.toContain('esc back')
  await p.ui.unmount()
})

test('keys: while the answer field has the focus every letter and Enter are text; Esc still goes back', async ($, on) => {
  const p = await panel($, on, quiet)
  await p.key('return')
  expect(await p.text()).toContain('click a letter')
  await p.focus('ans-docs-site')
  for (const key of ['p', 'l', 'u', 'q', 'j', 'left', 'right', 'k', 'up', 'down', 'return']) expect(await p.key(key)).toBe(false)
  expect(await p.text()).toContain('esc back')
  // off the field the letters switch tabs again
  await p.focus('back-list')
  expect(await p.key('l')).toBe(true)
  await p.key('p')
  await p.key('return')
  await p.focus('ans-docs-site')
  expect(await p.key('escape')).toBe(true)
  expect(await p.selected()).toContain('docs-site')
  // the field is gone, so its hold on the keys is too
  expect(await p.key('j')).toBe(true)
  await p.ui.unmount()
})

test('keys: a waiting banner keeps every key', async ($, on) => {
  const p = await panel($, on, { ...seeded, draft: { '#open': FULL.agents[0]!.name } })
  expect(await p.text()).toContain("Open shop-api's chat")
  for (const key of ['down', 'j', 'return', 'l']) expect(await p.key(key)).toBe(false)
  await p.ui.unmount()
})

for (const banner of ['#open', '#switch'] as const)
  test(`keys: Esc closes the ${banner} banner first, and only the next Esc goes back`, async ($, on) => {
    const at = { tab: 'projects', id: 'docs-site' }
    const nav = { sel: { projects: { id: at.id, index: 0 } }, open: at }
    const p = await panel($, on, { ...seeded, nav, draft: { [banner]: FULL.agents[0]!.name } })
    expect(await p.text()).toContain('×')
    expect(await p.text()).toContain('esc back')
    expect(await p.key('escape')).toBe(true)
    expect(await p.text()).not.toContain('×')
    expect(await p.text()).toContain('esc back')
    expect(await p.key('escape')).toBe(true)
    expect(await p.text()).not.toContain('esc back')
    await p.ui.unmount()
  })

test('keys: Enter on another button presses that button, not the row', async ($, on) => {
  const p = await panel($, on, seeded)
  for (const element of ['cleanup', 'refresh', 'tab-ledger']) {
    await p.focus(element)
    expect(await p.key('return')).toBe(false)
  }
  await p.focus(undefined)
  expect(await p.key('return')).toBe(true)
  expect(await p.text()).toContain('▾ docs-site')
  await p.ui.unmount()
})

test('keys: moving on takes the ring along, so Enter never presses a button that was left', async ($, on) => {
  const p = await panel($, on, seeded)
  await p.focus('cleanup')
  await p.key('down')
  expect(p.focused.at(-1)).toMatch(/^row-storefront/)
  expect(await p.key('return')).toBe(true)
  expect(await p.text()).toContain('esc back')
  await p.key('escape')
  // a clicked tab, then another tab's letter
  await p.focus('tab-projects')
  await p.key('l')
  expect(p.focused.at(-1)).toBe('tab-ledger')
  expect(await p.key('return')).toBe(true)
  expect(await p.text()).toContain('MODEL')
  await p.ui.unmount()
})

test('keys: in a question Enter goes to the answer field, and b goes back', async ($, on) => {
  const p = await panel($, on, quiet)
  await p.key('return')
  expect(await p.key('return')).toBe(true)
  expect(p.focused).toEqual(['ans-docs-site'])
  // now it is the field's: Enter sends, b is a letter
  expect(await p.key('return')).toBe(false)
  expect(await p.key('b')).toBe(false)
  await p.key('escape')
  expect(await p.key('b')).toBe(false)
  await p.key('return')
  expect(await p.key('b')).toBe(true)
  expect(await p.selected()).toContain('docs-site')
  await p.ui.unmount()
})

// the kit's presses run in the plugin's own copy of the module, so the two closers are called directly, on
// the copy whose hooks this file drives
test('closing a banner or the peek view leaves no old button for Enter to press', async ($, on) => {
  const p = await panel($, on, quiet)
  for (const [button, close] of [
    ['open-cancel', () => dismiss(p.own, '#open')],
    ['switch-ok', () => dismiss(p.own, '#switch')],
    ['back', () => backToBoard(p.own)],
  ] as const) {
    await p.focus(button)
    expect(await p.key('return')).toBe(false)
    await close()
    expect(await p.key('return')).toBe(true)
    // and in the question it opened, Enter reaches the field
    expect(await p.key('return')).toBe(true)
    expect(p.focused.at(-1)).toBe('ans-docs-site')
    await p.key('escape')
  }
  await p.ui.unmount()
})

test('leaving a detail withdraws "pause now?"', async ($, on) => {
  const p = await panel($, on, { ...seeded, expanded: ['proj:shop-api'] })
  const toLead = async () => {
    await p.key('p')
    await p.key('home')
    for (let i = 0; i < 4; i++) await p.key('down')
    expect(await p.selected()).toContain('lead')
    await p.key('return')
  }
  for (const leave of ['escape', 'l']) {
    await toLead()
    expect(await p.text()).toContain('s: pause')
    await p.ui.press({ key: 'pause-shop-api' })
    expect(await p.text()).toContain('pause now?')
    await p.key(leave)
    await toLead()
    expect(await p.text()).toContain('s: pause')
    expect(await p.text()).not.toContain('pause now?')
    await p.key('escape')
  }
  await p.ui.unmount()
})

test('keys: the peek view gives up only Esc, back to the detail it was opened from', async ($, on) => {
  const p = await panel($, on, { ...quiet, view: '' })
  await p.key('return')
  p.seed('view', FULL.agents[1]!.name)
  for (const key of ['p', 'j', 'return']) expect(await p.key(key)).toBe(false)
  expect(await p.key('escape')).toBe(true)
  const text = await p.text()
  expect(text).toContain('docs-site')
  expect(text).toContain('esc back')
  await p.ui.unmount()
})

test('focus: a row the person focuses is selected, and the ring follows the selection', async ($, on) => {
  const p = await panel($, on, seeded)
  expect(await p.focus('row-notes-cli')).toBe(false) // the ring still moves
  expect(await p.selected()).toContain('notes-cli')
  await p.key('down')
  expect(await p.selected()).toContain('mobile-app')
  expect(p.focused).toEqual(['row-mobile-app'])
  await p.ui.unmount()
})

test('wheel: moves the selection in a list and scrolls as usual in a detail', async ($, on) => {
  const p = await panel($, on, seeded)
  expect(await p.wheel(2)).toBe(true)
  expect(await p.selected()).toContain('shop-api')
  await p.key('l')
  await p.key('return')
  expect(await p.wheel(1)).toBe(false)
  await p.ui.unmount()
})

test('80 ledger rows at 44 columns: every row can be reached and the tab row never moves', async ($, on) => {
  const p = await panel($, on, seeded, 44, 30)
  await p.key('l')
  const check = async (position: string) => {
    const lines = await p.lines()
    expect(lines.length).toBe(30)
    expect(lines.at(-2)).toContain('[Ledger]')
    expect(lines.at(-2)).toContain('Questions')
    expect(lines.at(-3)).toContain(position)
  }
  await check('1-22 of 80')
  for (let i = 0; i < 21; i++) await p.key('down')
  await check('1-22 of 80')
  await p.key('down')
  await check('2-23 of 80')
  // the hooks here are a second copy of the module that never drew a list, so a page is the default 10 rows
  await p.key('pagedown')
  await check('12-33 of 80')
  await p.key('end')
  await check('59-80 of 80')
  expect((await p.lines()).at(-4)).toContain('▌')
  await p.key('up')
  await check('59-80 of 80')
  await p.key('home')
  await check('1-22 of 80')
  await p.ui.unmount()
})

test('the selection stays on its row when a new ledger row arrives, and moves to a neighbour when its row goes', async ($, on) => {
  const p = await panel($, on, seeded)
  await p.key('l')
  for (let i = 0; i < 3; i++) await p.key('down')
  const row = await p.selected()
  const fresh = ['2026-12-31', '23:59', 'new-task', 'toy-game', 'L0', 'sample-model', 'dispatched', 'new']
  p.seed('lists', { ...FULL.lists, ledger: [fresh, ...FULL.lists.ledger] })
  expect(await p.selected()).toBe(row)
  expect(await p.text()).toContain('toy-game')

  await p.key('p')
  await p.key('end')
  await p.key('return')
  p.seed('board', { ...FULL.board, projects: FULL.board.projects.slice(0, -1) })
  // the open row is gone: the list shows again, with the nearest row selected
  expect(await p.selected()).toContain('toy-game')
  await p.ui.unmount()
})

test('keys: an empty tab takes no movement and no Enter', async ($, on) => {
  const p = await panel($, on, { ...seeded, lists: { ledger: [], queue: [] } })
  await p.key('u')
  for (const key of ['down', 'j', 'return', 'end']) expect(await p.key(key)).toBe(false)
  expect(await p.text()).toContain('Nothing is queued.')
  await p.ui.unmount()
})

test('keys: right expands a project, left folds it from the project or from a child', async ($, on) => {
  const p = await panel($, on, seeded)
  await p.key('down')
  await p.key('down')
  expect(await p.selected()).toContain('▸ shop-api')
  expect(await p.key('left')).toBe(false)
  expect(await p.key('right')).toBe(true)
  expect(await p.selected()).toContain('▾ shop-api')
  expect(await p.key('right')).toBe(false)
  // the working task under it is open already
  await p.key('down')
  expect(await p.selected()).toContain('▾ Make the sample')
  for (let i = 0; i < 3; i++) await p.key('down')
  expect(await p.selected()).toContain('builder')
  // left on an agent closes its task, again the project
  expect(await p.key('left')).toBe(true)
  expect(await p.selected()).toContain('▸ Make the sample')
  expect(await p.text()).not.toContain('builder')
  expect(await p.key('left')).toBe(true)
  expect(await p.selected()).toContain('▸ shop-api')
  // the task stays as the owner left it
  await p.key('right')
  await p.key('down')
  expect(await p.selected()).toContain('▸ Make the sample')
  expect(await p.key('return')).toBe(true)
  expect(await p.selected()).toContain('▾ Make the sample')
  await p.key('up')
  expect(await p.key('left')).toBe(true)
  expect(await p.selected()).toContain('▸ shop-api')
  await p.ui.unmount()
})

test('keys: Enter expands, Enter on a child opens its detail, Esc returns to that child', async ($, on) => {
  const p = await panel($, on, seeded)
  await p.key('down')
  await p.key('down')
  expect(await p.key('return')).toBe(true)
  for (let i = 0; i < 3; i++) await p.key('down')
  const row = await p.selected()
  expect(row).toContain('designer')
  expect(await p.key('return')).toBe(true)
  expect(await p.text()).toContain('TASK GIVEN')
  expect(await p.key('left')).toBe(false)
  expect(await p.key('escape')).toBe(true)
  expect(await p.selected()).toBe(row)
  await p.ui.unmount()
})
