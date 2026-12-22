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
  ...more,
})

const agent = (project: string, id: string, more: Record<string, unknown>) => ({
  id,
  sessionId: `${id}-0000-4000-8000-000000000000`,
  name: `${project}-20260101-0900-sample-task-L1`,
  project,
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
