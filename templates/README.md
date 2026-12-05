# Templates

Sanitized, reusable personas for a multi-bot engineering team. They are written so you can copy them into a new bot's profile or description field.

They are not a dump of live internal prompts. Identifiers, employer details, and hidden system instructions have been left out. The usage rules in these templates match the standing rules in [docs/operating-rules.md](../docs/operating-rules.md). If a live bot still mentions an older "review every design" flow, treat that as stale.

## How to use them

1. Start with [`persona-profile.template.md`](persona-profile.template.md) for any new bot.
2. Use a role template when the bot's job is one of the common ones: [lead](engineering-lead.md), [specialist](specialist.md), [red team](red-team.md), or [arbiter](arbiter.md).
3. Fill in the placeholders (`{{NAME}}`, `{{REPORTS_TO}}`, and so on). Leave unused lines out rather than writing "none" unless the bot should say that out loud.
4. Keep the usage-rules block. That is the part that prevents a swarm from spending its budget on chatter.

A filled example of Michael's engineering roles, still without private identifiers, is in [`examples/engineering-swarm-roles.md`](examples/engineering-swarm-roles.md).
