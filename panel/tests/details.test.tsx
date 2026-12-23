// A task's detail view, the wrapping of long names, and the message for a stale session's close. All data
// is invented; unigent and the files it reads are stubbed here.
import { expect, test } from 'claude-code/testing'

import { detailOf, itemsOf, sectionOf, windowOf, wrapRow } from '../model'
import type { Data } from '../model'
import { cells, printFrame, render } from './draw'
import { FULL } from './fixtures'

declare const console: { log: (s: string) => void }

const TASK = '20260101-0900-sample-task'
const BRIEF = [
  '# Task brief',
  'Project: shop-api',
  'Goal: Make the sample search faster for every customer of the sample shop,',
  'also on the oldest sample catalogue.',
  '',
  'Done when:',
  '1. The test query takes less than 50 ms.',
  '2. The sample suite passes, including <every> negative case.',
  '',
  'Context: nothing of this is shown.',
].join('\n')
const RESULT = [
  '# Task result',
  'Status: needs input',
  'Summary: Added an index to the sample search.',
  'Question: keep the old index?',
  '- keep: both stay',
  '- drop: only the new one',
  'Branch: dev',
].join('\n')
const lead = {
  ...FULL.agents[0]!,
  helpers: [{ id: 'agent-builder', role: 'builder', what: 'Add the sample index', state: 'done', startedAt: Date.now() - 600000, lastAt: Date.now() - 300000 }],
  state: 'blocked',
  regStatus: 'needs-input',
  lastAt: Date.now() - 3600000,
  resultSummary: '',
}
const ID = `shop-api/task:${TASK}`

test('a section of a brief runs to the next label', () => {
  expect(sectionOf(BRIEF, 'Goal')).toBe('Make the sample search faster for every customer of the sample shop,\nalso on the oldest sample catalogue.')
  expect(sectionOf(BRIEF, 'Done when').split('\n').length).toBe(2)
  expect(sectionOf(RESULT, 'Question')).toContain('- drop: only the new one')
  expect(sectionOf(RESULT, 'Question')).not.toContain('Branch')
  expect(sectionOf('', 'Goal')).toBe('')
})

test('the task detail has the brief, the result, the question and every session', () => {
  const data: Data = {
    board: FULL.board as any,
    agents: [lead as any],
    lists: FULL.lists,
    docs: {
      [`shop-api/${TASK}`]: {
        goal: sectionOf(BRIEF, 'Goal'),
        doneWhen: sectionOf(BRIEF, 'Done when'),
        resultStatus: 'needs input',
        resultSummary: sectionOf(RESULT, 'Summary'),
        question: sectionOf(RESULT, 'Question'),
        resultAt: Date.now() - 60000,
      },
    },
  }
  const item = itemsOf('projects', data, {}, ['proj:shop-api']).find(x => x.id === ID)!
  const parts = detailOf('projects', item, data).parts
  const of = (label: string) => parts.find(p => 'label' in p && p.label === label) as any
  expect(of('TASK ID').value).toBe(TASK)
  expect(of('LEVEL').value).toBe('L1')
  expect(of('STARTED').value).toContain('01-01 09:00')
  expect(of('UPDATED').value).toContain('ago')
  // a brief's hard-wrapped lines are one paragraph again; list items keep their own lines
  expect(of('GOAL').text).toContain('sample shop, also on the oldest sample catalogue')
  expect(of('DONE WHEN').text.split('\n').length).toBe(2)
  // the brief is shown as written: nothing in angle brackets is taken for markup
  expect(of('DONE WHEN').text).toContain('<every>')
  expect(of('RESULT').text).toContain('Status: needs input')
  expect(of('RESULT').text).toContain('Added an index')
  expect(of('QUESTION').text).toContain('keep the old index?')
  expect(of('AGENTS').text).toContain('lead aaaa1111')
  expect(of('AGENTS').text).toContain('builder · done · Add the sample index')
  // with no files at all the sessions still show, and there is no empty heading
  const bare = detailOf('projects', item, { ...data, docs: {} }).parts.map(p => ('label' in p ? p.label : ''))
  expect(bare).toContain('AGENTS')
  expect(bare).not.toContain('DONE WHEN')
  expect(bare).not.toContain('QUESTION')
})

test('a long name keeps every word, on indented lines', () => {
  const data: Data = {
    board: FULL.board as any,
    agents: [{ ...lead, goal: 'Let the owner sort the rows of every view by the column they pick and keep that choice' } as any],
    lists: FULL.lists,
  }
  const item = itemsOf('projects', data, {}, ['proj:shop-api']).find(x => x.id === ID)!
  const title = 'Let the owner sort the rows of every view by the column they pick and keep that choice'
  for (const W of [44, 68, 90]) {
    const w = wrapRow(item, W, 24, true)
    const said = [w.first.replace(/^[▾▸] /, ''), ...w.rest.map(l => l.text).filter(Boolean)].join(' ')
    expect(said).toBe(title)
    for (const l of w.rest) expect(cells(l.guide + l.text)).toBeLessThanOrEqual(W)
    expect(w.marker).toBeGreaterThanOrEqual(0)
    expect(wrapRow(item, W, 24, false).marker).toBe(-1)
  }
  // a name that fits stays on its one line
  expect(wrapRow(item, 200, 120, false).rest).toEqual([])
})

test('the list window keeps the selected row, however many lines rows take', () => {
  expect(windowOf([1, 1, 1], 0, 0, 10)).toEqual([0, 3])
  expect(windowOf([1, 3, 3, 1], 3, 0, 5)).toEqual([2, 4])
  expect(windowOf([1, 3, 3, 1], 0, 2, 5)).toEqual([0, 2])
  // a row taller than the whole list still shows
  expect(windowOf([1, 8], 1, 0, 3)).toEqual([1, 2])
  expect(windowOf([], -1, 0, 3)).toEqual([0, 0])
})

async function open($: any, on: any, cols: number, closeOut: string) {
  const toasts: string[] = []
  const state: Record<string, unknown> = {
    board: { value: FULL.board, shape: 'board-6' },
    agents: { value: [lead], shape: 'agents-6' },
    expanded: { value: ['proj:shop-api'], shape: 'expanded-1' },
  }
  const written: Record<string, { value: unknown; version: number }> = {}
  on('ui.open', () => ({ value: { isPlaced: true } }))
  on('ui.toast', (_: any, e: any) => {
    toasts.push(String(e.message ?? e.text ?? JSON.stringify(e)))
    return { value: undefined }
  })
  on('ui.focus', () => ({ value: undefined }))
  on('ui.status', () => ({ value: undefined }))
  on('state.get', ((_: any, e: any, next: any) =>
    e.key in written ? { value: written[e.key] } : e.key in state ? { value: { value: state[e.key], version: 1 } } : next(e)) as any)
  on('state.set', ((_: any, e: any) => {
    const version = (written[e.key]?.version ?? 1) + 1
    if (e.key !== 'agents') written[e.key] = { value: e.value, version }
    return { value: { isSet: true, version } }
  }) as any)
  on('fs.list', () => ({ value: [] }))
  on('fs.stat', () => ({ value: { mtimeMs: Date.now(), size: 1 } }))
  on('fs.read', (_: any, e: any) => ({ value: String(e.path).endsWith('brief.md') ? BRIEF : RESULT }))
  on('process.run', (_: any, e: any) => {
    const argv: string[] = [...e.argv]
    const stdout = argv.includes('--list') ? 'aaaa1111\tyes\tyes\t\n' : argv.includes('close') ? closeOut : ''
    return { value: { exitCode: 0, stdout, stderr: '' } }
  })
  let draws = 0
  const props = () => ({ title: `unigent ${draws++}`, isFocused: true, bodyColumns: cols, placement: 'dock', scroll: { offset: 0, bodyRows: 60 }, view: {} })
  const ui = await $.ui.mount({ plugin: 'unigent', component: 'Pane', requestId: 'unigent-live', surface: 'terminal', props: props() } as any)
  const text = async (frame = '') => {
    await ui.redraw(props() as any)
    const wrapped: string[] = []
    const lines = render(await ui.drawn(), cols, false, wrapped)
    expect(wrapped).toEqual([])
    expect(lines.filter(l => cells(l) > cols)).toEqual([])
    if (frame) console.log(printFrame(frame, cols, 60, lines))
    return lines.join('\n')
  }
  return { ui, text, toasts }
}

test('the details marker opens the task and back returns to the same row', async ($, on) => {
  const p = await open($, on, 70, '')
  // a press on the task row folds it and selects it: its marker shows
  await p.ui.press({ key: `row-${ID}` })
  expect(await p.text('selected task row (70 cols)')).toContain('d: [details]')
  await p.ui.press({ key: `details-${ID}` })
  const detail = await p.text('task detail (70 cols)')
  for (const want of ['TASK ID', 'STARTED', 'GOAL', 'DONE WHEN', 'less than 50 ms', 'QUESTION', 'keep the old index?', 'AGENTS', 'lead aaaa1111', 'builder'])
    expect(detail).toContain(want)
  await p.ui.press({ key: 'back-list' })
  expect(await p.text()).toContain('d: [details]')
  await p.ui.unmount()
})

test('closing a stale session shows what unigent said, not an error', async ($, on) => {
  const p = await open($, on, 70, 'already stopped (stale entry): aaaa1111\n')
  await p.ui.press({ key: `row-${ID}` })
  await p.text()
  await p.ui.press({ key: 'close-task' })
  await p.text()
  await p.ui.press({ key: 'yes-aaaa1111' })
  expect(p.toasts.join('\n')).toContain('already stopped (stale entry): aaaa1111')
  expect(p.toasts.join('\n')).not.toContain('couldn')
  await p.ui.unmount()
})
