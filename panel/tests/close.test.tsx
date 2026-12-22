// Closing sessions from the panel: task labels, the confirm prompt and what gets run. unigent itself is
// stubbed here; its rules are tested in tests/e2e.sh. All data is invented.
import { expect, test } from 'claude-code/testing'

import { taskLabel } from '../model'
import { cells, printFrame, render } from './draw'
import { FULL } from './fixtures'

declare const console: { log: (s: string) => void }

const lead = FULL.agents[0]!
const session = (id: string, taskId: string, more: Record<string, unknown>) => ({
  ...lead,
  id,
  sessionId: `${id}-0000-4000-8000-000000000000`,
  name: `shop-api-${taskId}-L1`,
  taskId,
  state: 'blocked',
  helpers: [],
  isCurrent: false,
  regStatus: 'working',
  resultStatus: 'done',
  resultSummary: '',
  ...more,
})
const AGENTS = [
  session('aaaa1111', '20260101-0900-width-and-tree', { state: 'working', isCurrent: true, resultStatus: '' }),
  session('dddd4444', '20260101-0800-release-the-plugin-as-0', { resultSummary: 'Released 0.3.4.' }),
  session('eeee5555', '20260101-0700-let-the-owner-sort-rows', {}),
]
const LIST = 'aaaa1111\tno\tno\tit is working\ndddd4444\tyes\tyes\t\neeee5555\tyes\tyes\t\n'
const row = (id: string) => `row-shop-api/${id}-0000-4000-8000-000000000000`

async function open($: any, on: any) {
  const ran: string[][] = []
  const state: Record<string, unknown> = { board: { value: FULL.board, shape: 'board-6' }, agents: { value: AGENTS, shape: 'agents-5' } }
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('ui.toast', () => ({ value: undefined }))
  on('ui.focus', () => ({ value: undefined }))
  on('state.get', ((_: any, e: any, next: any) =>
    e.key in state ? { value: { value: state[e.key], version: 1 } } : next(e)) as any)
  on('process.run', (_: any, e: any) => {
    const argv: string[] = [...e.argv]
    if (argv.includes('close') && !argv.includes('--list')) ran.push(argv.slice(argv.indexOf('close')))
    return { value: { exitCode: 0, stdout: argv.includes('--list') ? LIST : '', stderr: '' } }
  })
  const ui = await $.ui.mount({
    plugin: 'unigent',
    component: 'Pane',
    requestId: 'unigent-board',
    surface: 'terminal',
    props: { title: 'unigent', isFocused: true, bodyColumns: 70, placement: 'dock', scroll: { offset: 0, bodyRows: 40 }, view: {} },
  } as any)
  const text = async (frame = '') => {
    let wrapped: string[] = []
    let lines: string[] = []
    // what may be closed is read in the background: draw until it is there
    for (let i = 0; i < 50; i++) {
      wrapped = []
      lines = render(await ui.drawn(), 70, false, wrapped)
      if (!lines.join('\n').includes('checking what can be closed')) break
    }
    expect(wrapped).toEqual([])
    expect(lines.filter(l => cells(l) > 69)).toEqual([])
    if (frame) console.log(printFrame(frame, 70, 40, lines))
    return lines.join('\n')
  }
  await ui.press({ key: 'row-shop-api' })
  return { ui, ran, text }
}

test('labels: a session is called after its task, and a release by its version', () => {
  expect(taskLabel('20260101-0900-width-and-tree')).toBe('width tree')
  expect(taskLabel('20260101-0800-release-the-plugin-as-0', '', 'Released 0.3.4.')).toBe('release 0.3.4')
})

test('an expanded project shows each session by its task and state', async ($, on) => {
  const p = await open($, on)
  const text = await p.text('expanded project (70 cols)')
  expect(text).toMatch(/● width tree +working/)
  expect(text).toMatch(/✓ release 0\.3\.4 +done/)
  expect(text).toMatch(/✓ owner sort rows +done/)
  expect(text).not.toContain('lead')
  await p.ui.unmount()
})

test('close session asks first; n keeps it, y closes it', async ($, on) => {
  const p = await open($, on)
  await p.ui.press({ key: row('dddd4444') })
  expect(await p.text('session detail (70 cols)')).toContain('x: Close session')
  await p.ui.press({ key: 'close-x-shop-api' })
  const asked = await p.text('confirm prompt (70 cols)')
  expect(asked).toContain('Close release 0.3.4?')
  expect(asked).toContain('y: yes, close')
  expect(asked).toContain('n: no, keep')
  expect(p.ran).toEqual([])
  await p.ui.press({ key: 'no-dddd4444' })
  expect(await p.text()).not.toContain('Close release 0.3.4?')
  expect(p.ran).toEqual([])
  await p.ui.press({ key: 'close-x-shop-api' })
  await p.ui.press({ key: 'yes-dddd4444' })
  expect(p.ran).toEqual([['close', 'shop-api', 'dddd4444']])
  await p.ui.unmount()
})

test('a working session offers no close and says why', async ($, on) => {
  const p = await open($, on)
  await p.ui.press({ key: row('aaaa1111') })
  const text = await p.text('working session (70 cols)')
  expect(text).toContain('Close session unavailable: it is working')
  expect(text).not.toContain('x: Close session')
  expect(text).toContain('f: Close finished sessions (2)')
  await p.ui.unmount()
})

test('close finished asks for every session, one by one', async ($, on) => {
  const p = await open($, on)
  await p.ui.press({ key: row('aaaa1111') })
  await p.ui.press({ key: 'close-f-shop-api' })
  expect(await p.text('close finished, first of two (70 cols)')).toContain('Close release 0.3.4? (1 of 2)')
  await p.ui.press({ key: 'no-dddd4444' })
  expect(await p.text()).toContain('Close owner sort rows? (2 of 2)')
  expect(p.ran).toEqual([])
  await p.ui.press({ key: 'yes-eeee5555' })
  expect(p.ran).toEqual([['close', 'shop-api', 'eeee5555', '--finished']])
  await p.ui.unmount()
})

test('leaving the detail withdraws the question', async ($, on) => {
  const p = await open($, on)
  await p.ui.press({ key: row('dddd4444') })
  await p.ui.press({ key: 'close-x-shop-api' })
  await p.ui.press({ key: 'back-list' })
  await p.ui.press({ key: row('dddd4444') })
  expect(await p.text()).not.toContain('Close release 0.3.4?')
  expect(p.ran).toEqual([])
  await p.ui.unmount()
})
