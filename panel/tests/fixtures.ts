// Invented data only: no real project, person or client. Times are relative to the run.
const ago = (min: number) => Date.now() - min * 60000

const proj = (name: string, more: Record<string, unknown>) => ({
  name,
  path: `/work/${name}`,
  status: 'idle',
  session: '-',
  task: '-',
  taskId: '-',
  level: '-',
  summary: '',
  question: '',
  nextStep: '',
  resultStatus: '',
  resultAt: 0,
  branch: '',
  base: '',
  ...more,
})

const agent = (project: string, id: string, more: Record<string, unknown>) => ({
  id,
  sessionId: `${id}-0000-4000-8000-000000000000`,
  name: `${project}-20260101-0900-sample-task-L1`,
  project,
  role: 'lead',
  helpers: [] as unknown[],
  taskId: '20260101-0900-sample-task',
  level: 'L1',
  state: 'blocked',
  startedAt: ago(40),
  goal: 'Make the sample search faster',
  last: 'Waiting after its result',
  isCurrent: true,
  regStatus: 'idle',
  lastAt: ago(20),
  resultStatus: '',
  resultSummary: '',
  resultNext: '',
  resultTs: '',
  ...more,
})

export const FIX = {
  board: {
    queued: 1,
    today: 3,
    at: '10:30',
    projects: [
      proj('shop-api', {
        session: 'aaaa1111',
        task: 'search speed',
        taskId: '20260101-0900-sample-task',
        level: 'L1',
        summary: 'Added an index to the sample search. The test query now takes 40 ms.',
        nextStep: 'Review the branch and push it.',
        resultStatus: 'done',
        resultAt: ago(30),
        branch: 'feature/faster-search',
      }),
      proj('docs-site', {
        session: 'bbbb2222',
        task: 'link check',
        taskId: '20260101-0900-sample-task',
        level: 'L2',
        summary: 'Fixed three broken links.',
        resultStatus: 'done',
        resultAt: ago(3000),
      }),
      proj('toy-game', { status: 'stopped', task: 'sound effects', summary: 'Stopped by the owner.' }),
      proj('old-prototype', { status: 'dormant' }),
    ],
  },
  agents: [
    agent('shop-api', 'aaaa1111', {}),
    agent('docs-site', 'bbbb2222', { level: 'L2', startedAt: ago(90) }),
  ],
  streams: {
    'shop-api-20260101-0900-sample-task-L1': [
      { kind: 'you', text: 'Make the sample search faster', ts: '09:00' },
      { kind: 'tool', text: 'Bash · Time the test query', ts: '09:02' },
      { kind: 'result', text: '40 ms', ts: '09:02' },
      {
        kind: 'text',
        text: '# Task result\nStatus: done\nSummary: Added an index to the sample search.\nNext step: Review the branch.',
        ts: '09:05',
      },
    ],
  },
}

// ---- a fuller board, for the frames -------------------------------------------------

const helper = (role: string, what: string, state: string, min: number) => ({
  id: `agent-${role}`,
  role,
  what,
  state,
  startedAt: ago(min),
  lastAt: ago(state === 'working' ? 0 : min - 1),
})

const LONG = 'storefront-checkout-service-rewrite'
const done = (summary: string, nextStep: string, min: number) => ({
  taskId: '20260101-0900-sample-task',
  summary,
  nextStep,
  resultStatus: 'done',
  resultAt: ago(min),
})
const day = (back: number) => {
  const d = new Date(Date.now() - back * 86400000)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
}
const EVENTS = [
  ['dispatched', 'aaaa1111'],
  ['finished', 'done'],
  ['pushed', 'feature/faster-search'],
  ['queued', 'daily cap: 8 of 8 tasks today, run it tomorrow or raise the cap'],
  ['watchdog-stop', 'over 30m'],
  ['replied', 'aaaa1111 (message, in place)'],
  ['finished', 'failed: the sample tests do not pass'],
  ['paused', 'aaaa1111'],
]
const NAMES = ['shop-api', 'docs-site', 'notes-cli', LONG]

export const FULL = {
  board: {
    queued: 3,
    today: 7,
    at: '10:30',
    version: '0.3.5',
    projects: [
      proj('docs-site', {
        session: 'bbbb2222',
        status: 'needs-input',
        level: 'L2',
        task: 'link check',
        ...done('Fixed three broken links. Twelve redirects remain.', 'Decide how redirects are counted.', 120),
        resultStatus: 'needs input',
        question:
          'Which count should the link check report? Should redirects count as broken (A) count them as broken or (B) list them separately in their own table.\n\nThe report is read by the release checklist, so a change here moves the number it shows.',
        branch: 'feature/link-check',
      }),
      proj(LONG, {
        status: 'failed',
        level: 'L3',
        task: 'split the payment step out of the checkout flow',
        ...done('The sample payment tests fail after the split: two of them expect the old order of events.', '', 300),
        resultStatus: 'failed',
      }),
      proj('shop-api', {
        session: 'aaaa1111',
        status: 'working',
        level: 'L1',
        task: 'search speed',
        ...done('Added an index to the sample search.', 'Review the branch and push it.', 180),
        branch: 'feature/faster-search',
        base: 'dev',
      }),
      proj('notes-cli', {
        level: 'L1',
        task: 'export command',
        ...done(
          'Added an export command that writes every note to one Markdown file, newest first, with its tags and date. The sample suite passes and the help text lists the new command and its two flags.',
          'Review the branch and push it.',
          30,
        ),
        branch: 'feature/export',
      }),
      proj('mobile-app', { level: 'L1', task: 'dark theme', ...done('Added a dark theme.', 'Try it on a phone.', 600) }),
      proj('data-pipeline', { status: 'paused', level: 'L2', task: 'nightly import of the sample records', ...done('Paused.', '', 1500) }),
      proj('toy-game', { status: 'stopped', level: 'L0', task: 'sound effects', summary: 'Stopped by the owner.' }),
      proj('old-prototype', { status: 'dormant' }),
    ],
  },
  agents: [
    agent('shop-api', 'aaaa1111', {
      state: 'working',
      regStatus: 'working',
      startedAt: ago(4),
      last: 'Bash · Time the sample search query again with the new index',
      helpers: [
        helper('designer', 'Draft two layouts for the sample results', 'done', 50),
        helper('builder', 'Add the index and its sample test', 'working', 3),
        helper('verifier', 'Check the sample search against the brief', 'idle', 12),
      ],
    }),
    agent('docs-site', 'bbbb2222', {
      level: 'L2',
      regStatus: 'needs-input',
      lastAt: ago(120),
      goal: 'Check every link in the sample docs',
      last: 'Asked how redirects should be counted in the report.',
    }),
    agent('notes-cli', 'cccc3333', {
      lastAt: ago(30),
      startedAt: ago(75),
      goal: 'Add an export command to the notes tool',
      last: 'done: Added an export command.',
      resultStatus: 'done',
      resultSummary: 'Added an export command that writes every note to one file.',
      resultNext: 'Review the branch and push it.',
    }),
  ],
  lists: {
    // newest first, as the panel reads it
    ledger: Array.from({ length: 80 }, (_, i) => [
      day(Math.floor(i / 12)),
      `${String(16 - (i % 12)).padStart(2, '0')}:${String((i * 7) % 60).padStart(2, '0')}`,
      `20260101-0900-sample-task-${i}`,
      NAMES[i % NAMES.length]!,
      'L1',
      'sample-model',
      ...EVENTS[i % EVENTS.length]!,
    ]),
    queue: [
      [`${day(0)} 09:12`, 'notes-cli', 'L1', '/home/sample/uhome/briefs/notes-cli-tags.md', 'daily cap: 8 of 8 tasks today'],
      [`${day(0)} 09:40`, LONG, 'L3', '/home/sample/uhome/briefs/checkout-retries.md', 'usage limit: the weekly window is at 92 percent'],
      [`${day(1)} 17:05`, 'mobile-app', 'L2', '/home/sample/uhome/briefs/mobile-app-offline.md', 'one task per project: a session is still running'],
    ],
  },
}
