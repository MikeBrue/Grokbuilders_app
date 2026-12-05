# Operating rules

These are standing rules for Michael's engineering bot team. They exist to keep a large team useful without burning the weekly usage budget on bots talking to each other.

## Why the rules exist

On November 20, 2026, an audit found that the engineering team was about 60% of Michael's Grok Bot usage. Most of that usage was bots messaging each other: default review flows, unprompted cross-checks, and background chatter between projects.

The original design sent every design to Eng_fmea for red-team review, then to ENG_comp for a cross-discipline check. That was thorough. It was also expensive when nobody had asked for a review. The send-everything-to-Eng_fmea flow was dropped the same day.

A related pressure showed up the same afternoon: weekly usage reached about 90.7%, so all heavy work was paused until the weekly reset on Monday, November 23. That pause became a standing rule of its own.

## The standing rules

### 1. The lead handles the request

Engineering answers requests itself by default. It brings in one or two specialists only when a job actually needs them, and it contacts those specialists directly.

- Eng_team and the engineering group chats are used only when a job truly needs several disciplines.
- Eng_fmea reviews a design only when Michael or Engineering explicitly asks.
- ENG_comp cross-checks a design only when asked.
- There is no default "send every design through the red team" flow.
- Specialists do not self-start reviews or message each other unprompted.

This was restated on November 23, after a small request still pulled in Eng_team, Eng_fmea, and ENG_comp: Engineering handles the work; specialists join only when the lead calls them in.

### 2. The team stays idle between projects

Between projects there are no recurring routines, no background checks, and no unprompted bot-to-bot messages. Work starts when Michael brings a project through Engineering. When the project is done, the bots go quiet again.

### 3. Heavy work pauses at about 90% of weekly usage

When weekly Grok usage reaches about 90%, heavy and non-simple work pauses across the team, including work the lead would otherwise hand to specialists. Simple notifiers and reminders keep running. Normal work resumes after the weekly reset.

## What the week after looked like

The chart below is each day's share of all Grok Bot usage for the week of November 23 to 30, 2026, rounded to whole percents, from Grok Bot's own usage report. Token counts were not available. The engineering swarm was quiet except on November 30.

![Weekly usage by bot, November 23–30, 2026](images/usage-nov-23-30-2026.png)

Approximate split by day (percent of that week's total usage):

| Day | Grok Bot | Engineering swarm | News, Finance, and others | Day's share of the week |
| --- | --- | --- | --- | --- |
| Mon Nov 23 | 5 | 2 | 5 | 12% |
| Tue Nov 24 | 16 | 0 | 3 | 19% |
| Wed Nov 25 | 2 | 0 | 2 | 4% |
| Thu Nov 26 | 13 | 0 | 1 | 14% |
| Fri Nov 27 | 5 | 0 | 1 | 6% |
| Sat Nov 28 | 4 | 0 | 7 | 11% |
| Sun Nov 29 | 3 | 1 | 1 | 5% |
| Mon Nov 30 | 7 | 19 | 3 | 29% |

The lesson was simple: a team of bots is only as good as its rules for talking to each other, and it costs the most when nobody is asking for anything.

## How the rules were rolled out

Engineering received the three usage-cut rules on November 20, wrote them into its own profile, and broadcast them once to the group chats and to the specialists that report to it directly. Each bot was told to rewrite its own description to match, and group leads were to pass the rules down once.

A few specialist profiles still describe the older "every design goes to Eng_fmea" review flow. The operating rules above override those leftovers. If you reuse the templates in this repository, start from the standing rules, not from a lagging profile.

## Approvals that sit alongside the usage rules

These are not usage controls, but they are part of how the team is allowed to act:

- The lead is the single point of contact. Questions, status, and approval requests go to Engineering, not around it.
- Anything that sends, spends, or posts needs a clear confirmation from Michael first.
- Phone calls, public posts, and third-party contact are off limits unless Michael has approved that specific action.
