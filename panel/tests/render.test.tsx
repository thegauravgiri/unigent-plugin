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
    const field = `│ ${p.value ?? ''}${p.value ? '' : '‹dim›' + ph}`
    return [`┌${'─'.repeat(Math.max(4, w - 12))}┐`, field, `└${'─'.repeat(Math.max(4, w - 12))}┘ [ ${p.submitLabel ?? 'submit'} ]`]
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
      const parts = kids.map((k: any) => render(k, 10000, annotate).join(' '))
      const sep = ' '.repeat(p.gap ?? 0)
      body = wrap(parts.join(sep), inner, undefined)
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
  { title: 'board · docked (70 cols)', cols: 70, rows: 45, state: { board: FIX.board, agents: FIX.agents }, shows: ['TO REVIEW', 'shop-api', 'open ⤢', 'watch ▸'] },
  {
    title: 'board · one agent working + one waiting for you (70 cols)',
    cols: 70,
    rows: 45,
    state: { board: withWaiting, agents: agentsWaiting },
    shows: ['1 need you', 'RUNNING', 'Should totals', 'open ⤢'],
  },
  {
    title: 'board · shop-api expanded (70 cols)',
    cols: 70,
    rows: 45,
    state: { board: FIX.board, agents: FIX.agents, expanded: ['shop-api'] },
    shows: ['feature/faster-search', 'open chat'],
  },
  {
    title: 'board · IDLE and OTHER unfolded (70 cols)',
    cols: 70,
    rows: 45,
    state: { board: FIX.board, agents: FIX.agents, expanded: ['#idle', '#other'] },
    shows: ['docs-site', 'toy-game', 'old-prototype'],
  },
  {
    title: 'board · narrow (44 cols, inline)',
    cols: 44,
    rows: 30,
    state: { board: withWaiting, agents: agentsWaiting },
    shows: ['▲1', 'docs-site'],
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
    shows: ['← board', 'you sent “hello” · delivered', 'Open in main chat (o)', 'one-line message to shop-api', 'b = board'],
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
