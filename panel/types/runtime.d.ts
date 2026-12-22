// What the hooks runtime has that TypeScript's es2023 library does not declare.
interface Uint8Array {
  toBase64(): string
}
