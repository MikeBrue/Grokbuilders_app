# Building with Grok Bot

A public look at how I, Michael Brue, use Grok Bot as an engineering workspace: a multi-bot team with clear reporting lines, the usage rules that keep it inexpensive to run, reusable methods, and a complete game built with a specialist bot.

This repository supports a Grok for Builders application. It is also a practical reference for anyone assembling a team of assistant bots.

Prepared and formatted by Grok Bot, Michael's assistant.

## Who I am

I am a systems and test engineer. My day-to-day work is failure-mode and effects analysis (FMEA), electromechanical integration, and test automation. I am a US Navy veteran and a systems thinker, and I am studying model-based systems engineering (MBSE) and SysML.

Since October 2026 I have used Grok Bot as a place to run real engineering and personal projects, with a team of bots that each have one job.

| 24 bots | 6 group chats | 18 engineering bots | 4 reporting levels |
| --- | --- | --- | --- |
| A general assistant plus finance, news, voice, a fast helper, a game-dev bot, and the engineering team | Five engineering rooms and one general team room | One lead, with specialists under it | From Engineering down to Eng_cad |

## What's in this repository

| Path | What it is |
| --- | --- |
| [docs/bot-team.md](docs/bot-team.md) | Org chart of the bot team, with each role in one line |
| [docs/operating-rules.md](docs/operating-rules.md) | Usage and coordination rules, and why they exist |
| [docs/methods.md](docs/methods.md) | How bots, routines, and skills are structured, plus the main workflow patterns |
| [templates/](templates/) | Sanitized, reusable persona and profile templates |
| [skills/](skills/) | Generic user-created skills that are safe to share |
| [game/](game/) | Gambit Swarm, a reverse tower-defense game (web prototype and Godot 4 port) |

## The short version of the rules

On November 20, 2026 I found that the engineering team was about 60% of my Grok Bot usage, mostly from bots messaging each other. I put standing rules in place across the team:

1. **Engineering answers requests itself** and calls one or two specialists only when a job needs them. Red-team review and cross-discipline checks happen only when asked.
2. **Between projects the team stays idle:** no recurring routines, background checks, or unprompted bot-to-bot messages.
3. **At about 90% of weekly usage**, heavy work pauses while simple notifiers and reminders keep running.

The usage chart for the week of November 23 to 30, 2026, after those rules were in place, is in [docs/operating-rules.md](docs/operating-rules.md). The engineering swarm was quiet except on November 30.

## What I have built with this setup

- **Gambit Swarm** (October 22, 2026). A reverse tower-defense game in which you program an attacking swarm with a node-graph "brain" and watch the battle run on its own. A web prototype and a Godot 4 port were built the same morning by the game-dev bot. The Godot port is about 11,000 lines of GDScript across 74 files; the web version has 88 unit tests. Source and screenshots are in [`game/`](game/).
- **Engineering team audit and usage rules** (November 20, 2026). I checked the live team against its hierarchy and communication map, then wrote the rules above.
- **Bambu Lab X1C remote control** (started October 23, 2026). A request to start, watch, and manage 3D prints from chat. Setup is still in progress.
- **Local offline AI stack** (November 18, 2026). Ollama, Open WebUI, and InvokeAI running on a Linux machine, later ported to a Windows laptop.

## Gambit Swarm

![Gambit Swarm battle view](docs/images/gambit-battle.png)

*Battle view from the Godot build: an attacking swarm on a path, with tower range rings.*

![Gambit Lab node-graph editor](docs/images/gambit-lab.png)

*Gambit Lab, where each unit type's behavior is wired as a node graph.*

## What I would do with more headroom

I would run the engineering team on more real projects, stress-test multi-bot coordination against the cost rules I already use, finish the hardware loop on the printer, and keep publishing write-ups like this one. A team of bots is only as good as its rules for talking to each other. Mine cost me the most when nobody was asking for anything.

## License

The contents of this repository are released under the [MIT License](LICENSE).
