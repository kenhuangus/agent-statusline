import { atom, read, update } from 'claude-code'
import type { Register } from 'claude-code'

import type { Turn } from '../types'

const last = atom({ plugin: 'session-awareness', key: 'last' } as const, null)
const isHidden = atom({ plugin: 'session-awareness', key: 'isHidden' } as const, false)

const compact = (n: number) =>
  n >= 1_000_000 ? `${(n / 1_000_000).toFixed(1)}M` : n >= 1000 ? `${(n / 1000).toFixed(1)}k` : `${n}`

const bar = (percent: number, width = 10) => {
  const filled = Math.min(width, Math.round((percent / 100) * width))

  return '█'.repeat(filled) + '░'.repeat(width - filled)
}

const windowName = (kind: string) =>
  kind === 'five_hour' ? '5h' : kind === 'seven_day' ? '7d' : kind === 'spend_limit' ? 'spend' : kind

async function describe($: any) {
  const usage = await $.session.usage()
  const { context } = usage
  const percent: number =
    context.percent ?? (context.tokens === undefined ? 0 : Math.round((context.tokens / context.window) * 100))

  const parts: string[] = [
    context.tokens === undefined
      ? `ctx — / ${compact(context.window)}`
      : `ctx ${bar(percent)} ${compact(context.tokens)}/${compact(context.window)} ${percent}%`,
  ]

  if (usage.cost) {
    parts.push(`$${usage.cost.usd.toFixed(2)}`)
  }

  for (const limit of usage.rateLimits as { kind: string; percentUsed: number }[]) {
    parts.push(`${windowName(limit.kind)} ${Math.round(limit.percentUsed)}%`)
  }

  const worstLimit = Math.max(0, ...(usage.rateLimits as { percentUsed: number }[]).map(l => l.percentUsed))

  return { text: parts.join(' · '), percent, worst: Math.max(percent, worstLimit) }
}

export const register: Register = on => {
  let startedAt = 0
  let tools = 0
  let isNudged = false

  on('session.start', async ($, e, next) => {
    $.ui.status((await describe($)).text)

    return next(e)
  })

  on('prompt.submit', async ($, e, next) => {
    startedAt = await $.clock.now()
    tools = 0

    return next(e)
  })

  on('tool.call', ($, e, next) => {
    tools += 1

    return next(e)
  })

  on('turn.complete', async ($, e, next) => {
    const seconds = startedAt === 0 ? 0 : Math.round(((await $.clock.now()) - startedAt) / 1000)
    const turn: Turn = { seconds, tools }
    await update($, last, () => turn)

    const { text, percent } = await describe($)
    $.ui.status(text)

    if (percent >= 85 && !isNudged) {
      isNudged = true
      $.ui.toast(`Context ${percent}% full — consider /compact`)
    } else if (percent < 70) {
      isNudged = false
    }

    if (seconds > 120) {
      $.ui.toast(`That turn took ${seconds}s`)
    }

    return next(e)
  })

  on('ui.render', { component: 'AbovePrompt' }, async ($, e, next) => {
    const turn = await read($, last)

    if (e.props.hasSurvey || (await read($, isHidden))) {
      return next(e)
    }

    const { text, worst } = await describe($)
    const { Box, Button, Text } = $.ui.resolve(e)
    const suffix = turn === null ? '' : ` · last turn ${turn.seconds}s, ${turn.tools} tools`

    return (
      <Box>
        <Text color={worst >= 85 ? 'red' : worst >= 60 ? 'yellow' : undefined} dimColor={worst < 60}>
          {text}
          {suffix}{' '}
        </Text>
        <Button key="hide" label="Hide" onPress={() => update($, isHidden, () => true)} />
      </Box>
    )
  })
}
