// The panel in VS Code: a plain control is a link, the columns are Boxes of fixed width, and the
// rows still open and fold. Invented data only.
import { expect, test } from 'claude-code/testing'

import { FULL } from './fixtures'

declare const console: { log: (s: string) => void }

const SHAPES: Record<string, string> = {
  board: 'board-6',
  agents: 'agents-6',
  streams: 'streams-2',
  sent: 'sent-2',
  view: 'view-1',
  draft: 'draft-1',
  lists: 'lists-1',
}

function mount($: any, on: any, state: Record<string, unknown> = {}) {
  const seeded: Record<string, unknown> = { ...FULL, ...state }
  // what the owner changes by pressing (tab, selection, folds) lives in the engine's own state
  delete seeded.tab
  delete seeded.nav
  delete seeded.expanded
  on('state.get', ((_: any, e: any, next: any) =>
    e.key in seeded && SHAPES[e.key] ? { value: { value: { shape: SHAPES[e.key], value: seeded[e.key] }, version: 1 } } : next(e)) as any)
  on('ui.open', () => ({ value: { isPlaced: true } }))
  return $.ui.mount({
    plugin: 'unigent',
    component: 'Pane',
    requestId: 'unigent-live',
    surface: 'vscode',
    props: { title: 'unigent', isFocused: true, bodyColumns: 70, placement: 'dock', scroll: { offset: 0, bodyRows: 12 }, view: {} },
  } as any)
}

type Node = { type?: string; props?: any; children?: any[] }
const all = (n: any): Node[] => (n && typeof n === 'object' ? [n, ...(n.children ?? []).flatMap(all)] : [])
const words = (n: any): string =>
  typeof n === 'string' ? n : n?.type === 'Markdown' ? String(n.props.text) : (n?.children?.length ? n.children.map(words).join("") : String(n?.props?.label ?? ""))

/** Press a link the way the webview does: the Markdown's key, and the href it carries. */
const press = (ui: any, key: string) => ui.press({ key, link: { href: `https:press/${encodeURIComponent(key)}` } })

test('vscode: no chrome on rows, tabs or title; only the shown tab is a button', async ($, on) => {
  const ui = await mount($, on)
  const nodes = all(await ui.drawn())
  const buttons = nodes.filter(n => n.type === 'Button')
  expect(buttons.map(b => words(b))).toEqual(['Projects'])
  expect(nodes.filter(n => n.type === 'Raster')).toEqual([])
  expect(words(await ui.drawn())).toContain('## unigent')
  // nothing is drawn with characters standing in for layout
  expect(words(await ui.drawn())).not.toMatch(/[├└│─▌]|\[Projects\]/)
  await ui.unmount()
})

test('vscode: header and rows share their column widths, and every row is listed', async ($, on) => {
  const ui = await mount($, on)
  const nodes = all(await ui.drawn())
  const rows = nodes.filter(n => n.type === 'Box' && String(n.props?.key ?? '').startsWith('r-'))
  // bodyRows is 12, but the webview scrolls the whole pane
  expect(rows.length).toBeGreaterThanOrEqual(FULL.board.projects.length)
  const header = nodes.find(n => n.props?.key === 'header')!
  const widths = (r: Node) => (r.children ?? []).map((c: any) => (c.props?.width ?? 0) + (c.props?.marginLeft ?? 0))
  // a row under a project moves its indent from the name column to the mark's, so the rest stays put
  const sum = (w: any[]) => [w[0] + w[1], ...w.slice(2)]
  for (const r of rows) expect(sum(widths(r))).toEqual(sum(widths(header)))
  for (const r of rows) expect(r.props!.flexWrap).toBe('nowrap')
  await ui.unmount()
})

test('vscode: a row folds its agents in and out, a tab link switches the view', async ($, on) => {
  const ui = await mount($, on)
  const count = async () => all(await ui.drawn()).filter(n => n.type === 'Box' && String(n.props?.key ?? '').startsWith('r-')).length
  const before = await count()
  await press(ui, 'row-shop-api')
  expect(await count()).toBeGreaterThan(before)
  await press(ui, 'row-shop-api')
  expect(await count()).toBe(before)
  await press(ui, 'tab-ledger')
  expect(all(await ui.drawn()).filter(n => n.type === 'Button').map(words)).toEqual(['Ledger'])
  await press(ui, 'tab-projects')
  expect(await count()).toBe(before)
  await ui.unmount()
})

test('vscode: a row with nothing under it opens its detail, and the title goes back', async ($, on) => {
  const ui = await mount($, on)
  await press(ui, 'tab-ledger')
  const first = all(await ui.drawn()).find(n => n.type === 'Markdown' && String(n.props?.key).startsWith('row-'))!
  await press(ui, first.props.key)
  expect(await ui.find({ key: 'back-list' })).toBeDefined()
  expect(words(await ui.drawn())).not.toContain('esc back')
  await press(ui, 'back-list')
  expect(await ui.find({ key: 'back-list' })).toBeUndefined()
  await ui.unmount()
})
