export type Turn = { seconds: number; tools: number }

declare module 'claude-code' {
  interface PluginState {
    'session-awareness': { last: Turn | null; isHidden: boolean }
  }
}
