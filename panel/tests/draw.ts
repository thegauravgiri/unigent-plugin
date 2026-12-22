// A rough terminal renderer for the drawn tree, so layouts can be read and checked in tests.
// It draws a plain Button with a hotkey as the terminal does ("o: chat"), and a row that is too
// wide wraps and is noted in `wrapped`, never cut away.
type El = { type: string; props?: any; children?: any[] }

/** A Raster's cells, decoded: [code point, foreground, background] triplets. */
export function cellsOf(cells: string): number[][] {
  const bytes = Uint8Array.from(atob(cells), c => c.charCodeAt(0))
  const words = new Uint32Array(bytes.buffer)
  return Array.from({ length: words.length / 3 }, (_, i) => [words[i * 3]!, words[i * 3 + 1]!, words[i * 3 + 2]!])
}
const glyphs = (cells: string) => cellsOf(cells).map(c => String.fromCodePoint(c[0]!)).join('')

const STYLE = (p: any): string => {
  const t: string[] = []
  if (p?.color) t.push(p.color)
  if (p?.backgroundColor) t.push(`bg:${p.backgroundColor}`)
  if (p?.bold) t.push('b')
  if (p?.dimColor) t.push('dim')
  if (p?.underline) t.push('u')
  return t.length ? `‹${t.join(',')}›` : ''
}

const bare = (s: string) => s.replace(/‹[^›]*›|⟨btn⟩/g, '')
export const cells = (s: string) => [...bare(s)].length

function textOf(n: any, annotate: boolean): string {
  if (n == null || n === false) return ''
  if (typeof n === 'string' || typeof n === 'number') return String(n)
  const kids = (n.children ?? []).map((c: any) => textOf(c, annotate)).join('')
  if (n.type === 'Text' && annotate && kids) return STYLE(n.props) + kids
  return kids
}

function wrap(s: string, w: number, mode: string | undefined, wrapped: string[]): string[] {
  if (w <= 0 || cells(s) <= w) return [s]
  if (mode === 'truncate-end') return [[...s].slice(0, w - 1).join('') + '…']
  wrapped.push(bare(s))
  const out: string[] = []
  let line = ''
  for (const word of s.split(' ')) {
    const cand = line ? line + ' ' + word : word
    if (cells(cand) > w && line) {
      out.push(line)
      line = word
    } else line = cand
    while (!line.includes('‹') && [...line].length > w) {
      out.push([...line].slice(0, w).join(''))
      line = [...line].slice(w).join('')
    }
  }
  if (line) out.push(line)
  return out
}

export function render(n: any, w: number, annotate = false, wrapped: string[] = []): string[] {
  const go = (k: any, width: number) => render(k, width, annotate, wrapped)
  const cut = (s: string, width: number, mode?: string) => wrap(s, width, mode, wrapped)
  if (n == null || n === false || n === true) return []
  if (typeof n === 'string' || typeof n === 'number') return cut(String(n), w)
  const el = n as El
  const p = el.props ?? {}
  const kids = (el.children ?? []).filter((c: any) => c != null && c !== false && c !== true)
  if (el.type === 'Text') return cut(textOf(el, annotate), w, p.wrap)
  if (el.type === 'Markdown')
    return String(p.text ?? '')
      .split('\n')
      .flatMap(l => cut((annotate ? '‹md›' : '') + l.replace(/\*\*(.+?)\*\*/g, '$1').replace(/`([^`]+)`/g, '$1').replace(/^- /, '• '), w))
  if (el.type === 'Raster') return [glyphs(String(p.cells))]
  if (el.type === 'Progress') return cut(`◐ ${p.label ?? ''}`, w, 'truncate-end')
  if (el.type === 'Button') {
    const inner = kids.length ? kids.map((k: any) => go(k, 10000).join(' ')).join('') : p.label || ''
    if (!p.plain) return cut(`[ ${inner} ]`, w)
    return cut((annotate ? '⟨btn⟩' : '') + (p.hotkey ? `${p.hotkey}: ` : '') + inner, w)
  }
  if (el.type === 'Input') {
    const ph = p.placeholder ?? ''
    return cut(`${p.label ? `${p.label}: ` : ''}${p.value ? p.value : (annotate ? '‹dim›' : '') + ph}`, w)
  }
  if (el.type !== 'Box') return kids.flatMap((k: any) => go(k, w))

  const ml = p.marginLeft ?? 0
  const padX = p.paddingX ?? 0
  const border = !!p.borderStyle
  let inner = w - ml - (border ? 2 : 0) - padX * 2
  if (typeof p.width === 'number') {
    if (p.width > inner) wrapped.push(`a Box of width ${p.width} in ${inner} cells`)
    else inner = p.width
  }
  let body: string[] = []
  if (p.flexDirection === 'column') {
    kids.forEach((k: any, i: number) => {
      if (i > 0 && p.gap) for (let g = 0; g < p.gap; g++) body.push('')
      const kp = (k as El)?.props ?? {}
      for (let m = 0; m < (kp.marginTop ?? 0); m++) body.push('')
      body.push(...go(k, inner))
      for (let m = 0; m < (kp.marginBottom ?? 0); m++) body.push('')
    })
  } else {
    // row: lay children side by side on one logical line, then wrap
    const sep = ' '.repeat(p.gap ?? 0)
    const colIdx = kids.findIndex((k: any) => k?.type === 'Box' && (k.props?.flexDirection === 'column' || k.props?.width))
    if (colIdx > 0) {
      const pre = kids.slice(0, colIdx).map((k: any) => go(k, 10000).join(' ')).join(sep)
      const plen = cells(pre)
      const sub = go(kids[colIdx], Math.max(4, inner - plen))
      body = sub.map((l, i) => (i === 0 ? pre : ' '.repeat(plen)) + l)
    } else {
      body = cut(kids.map((k: any) => go(k, 10000).join(' ')).join(sep), inner)
    }
  }
  if (border) {
    const bw = Math.max(...body.map(cells), 0) + padX * 2
    const edge = '─'.repeat(Math.min(bw, w - ml - 2))
    body = [`╭${edge}╮`, ...body.map(l => `│${' '.repeat(padX)}${l}`), `╰${edge}╯`]
  }
  return body.map(l => ' '.repeat(ml) + l)
}

/** A framed copy of a drawing for the test output; each line starts "FRAME|". */
export function printFrame(title: string, cols: number, bodyRows: number, lines: string[]): string {
  return [
    `FRAME|===== ${title} · ${lines.length} rows (viewport ${bodyRows}) =====`,
    `FRAME|┌${'─'.repeat(cols)}┐`,
    ...lines.map(l => `FRAME|│${l}${' '.repeat(Math.max(0, cols - cells(l)))}│`),
    `FRAME|└${'─'.repeat(cols)}┘`,
  ].join('\n')
}
