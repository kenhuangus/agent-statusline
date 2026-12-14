# session-awareness

A Claude Code mod that keeps session health in view. One line goes in the status line and in a band above the prompt, for example `ctx ████░░░░░░ 82.4k/200.0k 41% · $1.37 · 5h 23% · 7d 7%`.

- Context tokens used against the model's window, as a bar and a percentage.
- Session cost in US dollars, and the 5-hour and 7-day rate-limit windows when the session reports them.
- The last turn's duration and tool-call count, in the band.
- Dim below 60%, yellow from 60%, red from 85% (the worst of context and rate limits).
- A toast suggests `/compact` once when context reaches 85%, and re-arms after it drops below 70%. It never compacts for you.
- A toast when a turn takes over two minutes.
- A Hide button removes the band for the session; the status line stays.

## Install

At the prompt of a terminal session:

```
/plugin install session-awareness --marketplace kenhuangus/mods
```

From a shell:

```
claude plugin install session-awareness --marketplace kenhuangus/mods
```
