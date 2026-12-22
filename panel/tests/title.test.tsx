// The moving title: only the banner's Rasters are repainted, and no timer outlives a panel
// that nobody sees. The fixtures are invented.
import { expect, mock, test } from 'claude-code/testing'

import { cellsOf, render } from './draw'
import { FULL } from './fixtures'
import { TITLE_PATTERNS, TITLE_PATTERN_STEPS, TITLE_STEP_MS, titleColour, titleColourAt } from '../model'

const SHAPES: Record<string, string> = {
  board: 'board-6',
  agents: 'agents-6',
  lists: 'lists-1',
}
const PANE = { id: 'unigent-board', title: 'unigent', isShown: true, isFocused: true, isPlaced: true }

/** The machine under the panel: a mocked clock, the open panes, the terminal's focus and every repaint. */
function world($: any, on: any, env: Record<string, string> = {}) {
  const w = {
    clock: mock.clock(on),
    panes: [PANE] as (typeof PANE)[],
    focus: 'focused',
    blits: [] as { key: string; cells: string }[],
    renders: 0,
    gone: false,
  }
  mock.env(on, env)
  on('ui.panes', () => ({ value: w.panes }))
  on('ui.blit', (_: any, e: any) => {
    w.blits.push({ key: e.key, cells: e.cells })
    return { value: w.gone ? { deny: 'not mounted' } : {} }
  })
  on('state.get', ((_: any, e: any, next: any) => {
    if (e.key === 'focus') return { value: { value: w.focus, version: 1 } }
    if (e.key === 'board') w.renders++
    return e.key in SHAPES ? { value: { value: { shape: SHAPES[e.key], value: (FULL as any)[e.key] }, version: 1 } } : next(e)
  }) as any)
  return w
}

let draws = 0
const props = (cols: number) => ({
  title: `unigent ${draws++}`, // changed props make the kit draw again
  isFocused: true,
  bodyColumns: cols,
  placement: 'dock',
  scroll: { offset: 0, bodyRows: 30 },
  view: {},
})
const mount = ($: any, cols = 70) =>
  $.ui.mount({ plugin: 'unigent', component: 'Pane', requestId: 'unigent-board', surface: 'terminal', props: props(cols) } as any)

function nodes(n: any, type: string, out: any[] = []): any[] {
  if (n?.type === type) out.push(n)
  for (const c of n?.children ?? []) nodes(c, type, out)
  return out
}
const colours = (cells: string) => cellsOf(cells).map(c => c[1])

test('title: two steps give other colours, only the title is repainted and the rows stay', async ($, on) => {
  const w = world($, on)
  const ui = await mount($)
  const first = await ui.drawn()
  const renders = w.renders
  await w.clock.advance(TITLE_STEP_MS * 2)
  expect(w.blits.map(b => b.key)).toEqual(['title-0', 'title-1', 'title-0', 'title-1'])
  expect(colours(w.blits[0]!.cells)).not.toEqual(colours(w.blits[2]!.cells))
  expect(w.renders).toBe(renders) // nothing was drawn again
  // a later redraw (the board's own refresh) carries the colours on, and the list is as it was
  await ui.unmount()
  const again = await mount($)
  const second = await again.drawn()
  expect(colours(nodes(second, 'Raster')[0]!.props.cells)).not.toEqual(colours(nodes(first, 'Raster')[0]!.props.cells))
  expect(render(second, 70).slice(2)).toEqual(render(first, 70).slice(2))
  await again.unmount()
})

for (const [why, change] of [
  ['the panel is gone', (w: any) => (w.panes = [])],
  ['the panel is behind another tab', (w: any) => (w.panes = [{ ...PANE, isShown: false }])],
  ['the terminal is not focused', (w: any) => (w.focus = 'blurred')],
] as const) {
  test(`title: it rests when ${why}`, async ($, on) => {
    const w = world($, on)
    const ui = await mount($)
    await w.clock.advance(TITLE_STEP_MS)
    change(w)
    w.blits.length = 0
    await w.clock.advance(TITLE_STEP_MS * 3)
    expect(w.blits).toEqual([])
    // the timer is gone, not idling: what comes back does not move until something starts it
    w.panes = [PANE]
    w.focus = 'focused'
    await w.clock.advance(TITLE_STEP_MS * 3)
    expect(w.blits).toEqual([])
    await ui.unmount()
  })
}

test('title: unmounting the panel clears the timer', async ($, on) => {
  const w = world($, on)
  const ui = await mount($)
  await w.clock.advance(TITLE_STEP_MS * 2)
  expect(w.blits.length).toBe(4)
  // the engine refuses a repaint of a panel that is no longer mounted
  w.gone = true
  await ui.unmount()
  await w.clock.advance(60000)
  expect(w.blits.length).toBe(5) // the one refused try, and nothing after it
})

test('title: where focus is unknown it rests after five quiet minutes', async ($, on) => {
  const w = world($, on)
  w.focus = 'unknown'
  const ui = await mount($)
  await w.clock.advance(5 * 60000 + TITLE_STEP_MS * 5)
  const painted = w.blits.length
  expect(painted).toBe(((5 * 60000) / TITLE_STEP_MS) * 2)
  await w.clock.advance(60000)
  expect(w.blits.length).toBe(painted)
  await ui.unmount()
})

for (const off of ['0', 'off']) {
  test(`title: UNIGENT_TITLE_ANIMATE=${off} is the static rainbow, with no timer`, async ($, on) => {
    const w = world($, on, { UNIGENT_TITLE_ANIMATE: off })
    const ui = await mount($)
    const tree = await ui.drawn()
    expect(nodes(tree, 'Raster')).toEqual([])
    const letters = nodes(tree, 'Text').filter(n => String(n.props?.color).startsWith('#') && /^[█▀▄]$/.test(n.children?.[0]))
    expect(letters[0]!.props.color).toBe(titleColour(0, 27))
    expect(letters.at(-1)!.props.color).toBe(titleColour(25, 27)) // the row ends in a space
    await w.clock.advance(TITLE_STEP_MS * 5)
    expect(w.blits).toEqual([])
    await ui.unmount()
  })
}

test('title: the compact title of a narrow panel stays still', async ($, on) => {
  const w = world($, on)
  const ui = await mount($, 30)
  expect(nodes(await ui.drawn(), 'Raster')).toEqual([])
  await w.clock.advance(TITLE_STEP_MS * 5)
  expect(w.blits).toEqual([])
  await ui.unmount()
})

test('title: five patterns, each fading into the next without a jump', () => {
  expect(TITLE_PATTERNS.map(p => p.name)).toEqual(['rainbow', 'sunset', 'ocean', 'neon', 'aurora'])
  const rgb = (hex: string) => [1, 3, 5].map(i => parseInt(hex.slice(i, i + 2), 16))
  let biggest = 0
  for (let step = 0; step < TITLE_PATTERN_STEPS * TITLE_PATTERNS.length; step++)
    for (let i = 0; i < 27; i++) {
      const a = rgb(titleColourAt(step, i, 27))
      const b = rgb(titleColourAt(step + 1, i, 27))
      biggest = Math.max(biggest, ...a.map((v, k) => Math.abs(v - b[k]!)))
    }
  expect(biggest).toBeLessThan(96) // no channel flashes from one step to the next
})
