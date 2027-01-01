import type { EngineInterface } from 'claude-code'

// What the VS Code extension needs drawn differently. Its webview gives every Button button chrome,
// sets text in a proportional font (spaces align nothing) and sends a panel no keys. A link in a
// Markdown with a press handler is the one thing it draws clickable and bare, so that is what a
// plain Button becomes there. The terminal gets its own elements back untouched.

/** The elements of the surface that draws; in VS Code, with its own Button. */
export function elements($: EngineInterface, e: any): any {
  const table: any = $.ui.resolve(e)
  if (e.surface !== 'vscode') return table
  const { Box, Button, Markdown } = table
  const Press = ({ children, plain, hotkey, onPress, key, ...rest }: any) => {
    // an action keeps a real button, a quiet one; `plain` there would still be chrome, only louder
    if (!plain || hotkey)
      return (
        <Button key={key} {...rest} {...(plain ? { dimColor: true } : {})} {...(hotkey ? { hotkey } : {})} onPress={onPress}>
          {children}
        </Button>
      )
    const texts = leaves(children)
    const label = texts.map(t => t.text).join('').trim()
    const link = `[${escape(label)}](https:press/${encodeURIComponent(String(key)).replace(/[()]/g, c => (c === '(' ? '%28' : '%29'))})`
    // the webview gives a Markdown the whole width; a Box around it takes only its words
    return (
      <Box flexShrink={0}>
        <Markdown
          key={key}
          dimColor={texts.every(t => t.dim)}
          text={texts.some(t => t.bold) ? `**${link}**` : link}
          onLinkPress={(_: unknown, press: unknown) => onPress(press)}
        />
      </Box>
    )
  }
  return { ...table, Button: Press }
}

/** The strings under a Button, with the two styles a link can still show. */
function leaves(node: any, dim = false, bold = false): { text: string; dim: boolean; bold: boolean }[] {
  if (node == null || node === false || node === true) return []
  if (Array.isArray(node)) return node.flatMap(n => leaves(n, dim, bold))
  if (typeof node !== 'object') return String(node) ? [{ text: String(node), dim, bold }] : []
  return leaves(node.children ?? node.props?.children, dim || !!node.props?.dimColor, bold || !!node.props?.bold)
}

/** A label as markdown that reads as the plain words. */
const escape = (s: string) => s.replace(/\s+/g, ' ').replace(/[\\`*_[\]<>&~]/g, '\\$&')
