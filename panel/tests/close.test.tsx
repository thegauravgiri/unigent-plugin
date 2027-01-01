// Closing sessions from the panel: task labels, the confirm prompt and what gets run. unigent itself is
// stubbed here; its rules are tested in tests/e2e.sh. All data is invented.
import { expect, test } from 'claude-code/testing'

import { plain, taskTitle, wordClip } from '../model'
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
  goal: '',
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
const task = (id: string) => `row-shop-api/task:${id}`
const LIST = 'aaaa1111\tno\tno\tit is working\ndddd4444\tyes\tyes\t\neeee5555\tyes\tyes\t\n'
const row = (id: string) => `row-shop-api/${id}-0000-4000-8000-000000000000`

async function open($: any, on: any) {
  const ran: string[][] = []
  const state: Record<string, unknown> = { board: { value: FULL.board, shape: 'board-6' }, agents: { value: AGENTS, shape: 'agents-6' } }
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
    requestId: 'unigent-live',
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
  /** open a finished task, then its lead's row */
  const lead = async (taskId: string, id: string) => {
    await ui.press({ key: task(taskId) })
    await ui.press({ key: row(id) })
  }
  return { ui, ran, text, lead }
}

test('titles: a task is called by its goal in words, and a release by its version', () => {
  expect(taskTitle('20260101-0900-width-and-tree', 'Make the panel wider, and draw a tree.')).toBe('Make the panel wider, and draw a tree')
  expect(taskTitle('20260101-0900-group-by-task', "In the live panel's Projects tab, group agents by task.")).toBe('Group agents by task')
  expect(taskTitle('20260101-0900-release-the-plugin-as-0', '', 'Released 0.3.4.')).toBe('Release 0.3.4')
  // with no brief and no result the slug's words are all there is
  expect(taskTitle('20260101-0900-auto-resume')).toBe('Auto resume')
})

test('long titles are cut after a whole word', () => {
  const title = '▾ Make auto-resume continue a task session after the computer slept'
  for (let n = 8; n < title.length; n++) {
    const cut = wordClip(title, n)
    expect([...cut].length).toBeLessThanOrEqual(n)
    const kept = cut.slice(0, -1)
    expect(title.startsWith(kept)).toBe(true)
    // a word is broken only when no whole one fits
    if (n >= 8) expect([' ', ',', '.'].includes(title[kept.length]!)).toBe(true)
  }
})

test('a raw command is never a note; sentences are', () => {
  for (const c of ["sed '' 's/a/b/'", 'git check-ignore .env.local', 'php artisan voxco:test --id=1', 'cd /work && ls', 'npm run build -- --watch'])
    expect(plain(c)).toBe('')
  for (const s of ['Make sure the tests pass.', 'push the branch and open a PR', 'Find out why about 65 rows are missing']) expect(plain(s)).toBe(s)
})

test('an expanded project shows its tasks; a working one is open and the finished ones closed', async ($, on) => {
  const p = await open($, on)
  const text = await p.text('a project with three tasks (70 cols)')
  expect(text).toMatch(/● ▾ Width and tree +working +◆ Claude Code +1 working/)
  expect(text).toMatch(/✓ ▸ Release 0\.3\.4 +done +◆ Claude Code +1 agent/)
  expect(text).toMatch(/● lead +working/)
  // the finished tasks' agents stay folded
  expect(text).not.toMatch(/✓ lead/)
  await p.ui.press({ key: task('20260101-0800-release-the-plugin-as-0') })
  expect(await p.text()).toMatch(/✓ lead +done +◆ Claude Code +Released…/)
  await p.ui.unmount()
})

test('close session asks first; n keeps it, y closes it', async ($, on) => {
  const p = await open($, on)
  await p.lead('20260101-0800-release-the-plugin-as-0', 'dddd4444')
  expect(await p.text('session detail (70 cols)')).toContain('x: Close session')
  await p.ui.press({ key: 'close-x-shop-api' })
  const asked = await p.text('confirm prompt (70 cols)')
  expect(asked).toContain('Close lead of Release 0.3.4?')
  expect(asked).toContain('y: yes, close')
  expect(asked).toContain('n: no, keep')
  expect(p.ran).toEqual([])
  await p.ui.press({ key: 'no-dddd4444' })
  expect(await p.text()).not.toContain('Close lead of Release 0.3.4?')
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
  expect(await p.text('close finished, first of two (70 cols)')).toContain('Close lead of Release 0.3.4? (1 of 2)')
  await p.ui.press({ key: 'no-dddd4444' })
  expect(await p.text()).toContain('Close lead of Let the owner sort rows? (2 of 2)')
  expect(p.ran).toEqual([])
  await p.ui.press({ key: 'yes-eeee5555' })
  expect(p.ran).toEqual([['close', 'shop-api', 'eeee5555', '--finished']])
  await p.ui.unmount()
})

test('leaving the detail withdraws the question', async ($, on) => {
  const p = await open($, on)
  await p.lead('20260101-0800-release-the-plugin-as-0', 'dddd4444')
  await p.ui.press({ key: 'close-x-shop-api' })
  await p.ui.press({ key: 'back-list' })
  await p.ui.press({ key: row('dddd4444') })
  expect(await p.text()).not.toContain('Close lead of Release 0.3.4?')
  expect(p.ran).toEqual([])
  await p.ui.unmount()
})
