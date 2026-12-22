// Another plugin in the panel's place. The test kit lets any number of plugins open one pane id, so the
// bottom hooks here refuse the second one with the engine's own words, and name the holder as it does.
import { expect, test } from 'claude-code/testing'
import type { On, Register } from 'claude-code'

const PLACE = '/sample/plugins/fake-board'

const fakeBoard: { name: string; register: Register } = {
  name: 'fake-board',
  register: on => {
    on('command.run', { command: 'fake' }, async $ => {
      await $.ui.open({ id: 'unigent-live' })
      return { text: 'opened' }
    })
  },
}

/** A second fake under the old local copy's name, which only has to be in the plugin list. */
function machine(on: On, listed: string[]) {
  const said: string[] = []
  let holder = ''
  on('env.get', () => ({ value: '' }))
  on('ui.open', (_, e, next) => {
    if (holder && holder !== next.origin.plugin)
      return { deny: `pane "${e.id}" is held by ${holder}: pick another id, or wait until ${holder} closes it` }
    holder = next.origin.plugin
    return { value: { isPlaced: true } }
  })
  on('ui.log', (_, e) => {
    said.push(e.text)
    return { value: undefined }
  })
  on('ui.toast', () => ({ value: undefined }))
  on('ui.status', () => ({ value: undefined }))
  on('clock.every', () => ({ value: undefined }))
  on('process.run', (_, e) => {
    const plugins = e.argv[1] === 'plugin' ? listed : []
    const stdout = JSON.stringify(plugins.map(name => ({ id: `${name}@inline`, scope: 'session', enabled: true, installPath: PLACE })))
    return { value: { exitCode: 0, stdout, stderr: '', isStdoutTruncated: false, isStderrTruncated: false } }
  })
  return said
}

const settle = () => Promise.resolve()
const run = (command: string) => ({ command, args: '' }) as any

test('a second plugin holding the pane id is named, with its path and how to remove it', { plugins: [fakeBoard] }, async ($, on) => {
  const said = machine(on, ['fake-board'])
  await $.command.run(run('fake'))
  await $.command.run(run('unigent'))
  const again: any = await $.command.run(run('unigent'))
  expect(again.text).toContain('not opened')
  expect(said.length).toBe(1)
  expect(said[0]).toContain('panel clash with plugin "fake-board"')
  expect(said[0]).toContain(PLACE)
  expect(said[0]).toContain('CLAUDE_CODE_PLUGIN_DIRS')
  expect(said[0]).not.toContain('\n')
})

test('no other plugin: no warning', async ($, on) => {
  const said = machine(on, ['unigent'])
  await $.command.run(run('unigent'))
  for (let i = 0; i < 20; i++) await settle()
  expect(said).toEqual([])
})

test('the old local copy is named even though it no longer shares the pane id', async ($, on) => {
  const said = machine(on, ['unigent-board'])
  await $.command.run(run('unigent'))
  for (let i = 0; i < 20; i++) await settle()
  expect(said.length).toBe(1)
  expect(said[0]).toContain('"unigent-board"')
  expect(said[0]).toContain(PLACE)
})

const namesFirst: { name: string; tier: 'prepend'; register: Register } = {
  name: 'fake-board',
  tier: 'prepend',
  register: on => {
    on('command.run', { command: 'fake' }, () => ({ text: 'fake' }))
  },
}

test('a plugin that took /unigent first is named, and the other command still registers', { plugins: [namesFirst] }, async ($, on) => {
  const said = machine(on, ['fake-board'])
  const names: string[] = []
  on('command.register', (_, e) => {
    if (e.name === 'unigent') return { deny: '"/unigent" refused: the plugin fake-board registered it already' }
    names.push(e.name)
    return { value: { command: e.name } }
  })
  on('session.id', () => ({ value: 'sample' }))
  on('session.cwd', () => ({ value: '/sample' }))
  on('session.start', (_, e) => ({ cwd: e.cwd }))
  await $.session.start({ cwd: '/sample', source: 'startup' } as any)
  expect(names).toEqual(['agent'])
  expect(said.length).toBe(1)
  expect(said[0]).toContain('it registered /unigent first')
})
