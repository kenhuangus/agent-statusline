/** @jsxImportSource @opentui/solid */
// OpenCode TUI plugin: session-awareness status line in the `app_bottom` slot.
//   ctx ████░░░░░░ 82.4k/131.1k 63% · $0.41 · llama.cpp/qwen4-35b-a3b · working 34s
// OpenCode transpiles .tsx TUI plugins with its bundled Solid/OpenTUI runtime, so no build step is needed.
// Register it in ~/.config/opencode/tui.json:  { "plugin": ["file:///C:/Users/<you>/.config/opencode/plugins/session-awareness-statusline.tsx"] }
import { createSignal, onCleanup, For, Show } from "solid-js"

const FULL = "\u2588"
const LITE = "\u2591"
const DOT = "\u00B7"

const compact = (n: number) =>
  n >= 1_000_000 ? `${(n / 1_000_000).toFixed(1)}M` : n >= 1000 ? `${(n / 1000).toFixed(1)}k` : `${Math.round(n)}`

const duration = (s: number) => (s >= 60 ? `${Math.floor(s / 60)}m${String(s % 60).padStart(2, "0")}s` : `${s}s`)

type Seg = { text: string; fg: any }

function StatusLine(props: { api: any }) {
  const api = props.api
  const theme = () => api.theme.current

  // A 1 s tick drives the turn timer and picks up route changes.
  const [tick, setTick] = createSignal(0)
  const timer = setInterval(() => setTick((t) => t + 1), 1000)
  onCleanup(() => clearInterval(timer))

  let busySince = 0
  let busySession = ""

  const sessionID = (): string | undefined => {
    tick()
    const route = api.route.current
    return route?.name === "session" ? (route.params?.sessionID as string | undefined) : undefined
  }

  const tone = (p: number) => (p >= 85 ? theme().error : p >= 60 ? theme().warning : theme().textMuted)
  const fill = (p: number) => (p >= 85 ? theme().error : p >= 60 ? theme().warning : theme().success)

  const bar = (p: number, width: number): Seg[] => {
    let f = Math.min(width, Math.round((Math.min(p, 100) / 100) * width))
    if (p > 0 && f === 0) f = 1
    const segs: Seg[] = []
    if (f > 0) segs.push({ text: FULL.repeat(f), fg: fill(p) })
    if (width - f > 0) segs.push({ text: LITE.repeat(width - f), fg: theme().textMuted })
    return segs
  }

  const segments = (): Seg[] => {
    const id = sessionID()
    if (!id) return []
    const muted = theme().textMuted
    const sep: Seg = { text: ` ${DOT} `, fg: muted }
    const out: Seg[] = []

    // Context: the latest assistant message's tokens against the model's context limit.
    const messages = api.state.session.messages(id) ?? []
    const last = [...messages].reverse().find((m: any) => m.role === "assistant" && m.tokens && m.tokens.output > 0)
    let ctxPct = 0
    if (last) {
      const t = last.tokens
      const used = t.input + t.output + t.reasoning + t.cache.read + t.cache.write
      const model = api.state.provider.find((p: any) => p.id === last.providerID)?.models?.[last.modelID]
      const limit: number | undefined = model?.limit?.context
      if (limit) {
        ctxPct = Math.round((used / limit) * 100)
        out.push({ text: "ctx ", fg: theme().text }, ...bar(ctxPct, 10), {
          text: ` ${compact(used)}/${compact(limit)} ${ctxPct}%`,
          fg: tone(ctxPct),
        })
      } else {
        out.push({ text: `ctx ${compact(used)} tokens`, fg: muted })
      }
    }

    // Session cost (local models report 0, which is hidden).
    const cost: number = api.state.session.get(id)?.cost ?? 0
    if (cost >= 0.005) {
      if (out.length) out.push(sep)
      out.push({ text: `$${cost.toFixed(2)}`, fg: muted })
    }

    // Provider/model of the latest reply.
    if (last) {
      if (out.length) out.push(sep)
      const provider = api.state.provider.find((p: any) => p.id === last.providerID)
      out.push({ text: `${provider?.name ?? last.providerID}/${last.modelID}`, fg: muted })
    }

    // Running turn timer.
    const status = api.state.session.status(id)
    if (status?.type === "busy" || status?.type === "retry") {
      if (busySession !== id || busySince === 0) {
        busySession = id
        busySince = Date.now()
      }
      const s = Math.max(0, Math.round((Date.now() - busySince) / 1000))
      if (out.length) out.push(sep)
      out.push({ text: `${status.type === "retry" ? "retrying" : "working"} ${duration(s)}`, fg: s > 120 ? theme().warning : muted })
    } else {
      busySince = 0
    }

    if (ctxPct >= 85) {
      out.push(sep, { text: "consider /compact", fg: theme().error })
    }
    return out
  }

  return (
    <Show when={segments().length > 0}>
      <box flexDirection="row" flexShrink={0} paddingLeft={2} paddingRight={2}>
        <For each={segments()}>{(seg) => <text fg={seg.fg}>{seg.text}</text>}</For>
      </box>
    </Show>
  )
}

export default {
  id: "session-awareness-statusline",
  tui: async (api: any) => {
    api.slots.register({
      order: 100,
      slots: {
        app_bottom() {
          return <StatusLine api={api} />
        },
      },
    })
  },
}
