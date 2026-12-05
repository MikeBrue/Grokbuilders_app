# Methods

How the bot team is structured, and the workflow patterns that make it usable.

## One bot, one job

Each bot has a narrow role, a reporting line, and a short description of when it is allowed to act. The description is the public contract:

- **Name and role.** What this bot is for, in one or two sentences.
- **Reporting line.** Who it reports to, and who reports to it, if anyone.
- **Group chat.** Which room it belongs in, if it belongs in one.
- **Usage rules.** Answer simple questions itself; call in at most one or two specialists; stay idle between projects; wait for an explicit request before doing red-team or cross-discipline review.

When someone asks a bot who it is or where it fits, it answers those four points directly. That keeps the hierarchy visible without a separate directory.

General assistants (Grok Bot, Finance, News, Voice, Flash, and the game-dev bot) sit beside the engineering team, not under it. They report to Michael. Engineering work goes through Engineering.

Reusable fill-in-the-blank versions of these personas are in [`templates/`](../templates/).

## Reporting lines and rooms

The engineering team has four levels, from Engineering down to specialists such as Eng_cad. Discipline leads also act as bridges: Eng_elec, Eng_mech, and Eng_program relay work between the ENG Bridge chat and their own group chats. Eng_team is the arbiter, not a standing manager. It is used only when a job truly needs several disciplines, then it breaks the work up, settles conflicts, and returns finished results to Engineering.

Group chats are for coordination, not for a standing daily standup. If a job can be done by the lead, or by the lead plus one specialist, it does not go into a room.

## Specialist call-in

This is the default execution pattern:

1. Michael brings a project or a question to Engineering (or to Grok Bot, which hands engineering work to Engineering).
2. Engineering answers it, or names the one or two specialists the job actually needs and contacts them directly.
3. Those specialists do the work and return the result to Engineering.
4. Engineering gives Michael one answer, not a thread of specialist chatter.

Eng_team and the group chats are a fallback for genuine multi-discipline jobs, not a default routing layer.

## FMEA red team, on request

Eng_fmea is a specialist red team, not a gate that every artifact must pass. When Engineering (or Michael) asks for a review, Eng_fmea runs failure-mode and effects analysis — typically severity, occurrence, detection, and risk priority — and looks for weak points, hidden assumptions, and missed failure modes. It coordinates fixes with the owning discipline bot and then stops.

ENG_comp plays a similar on-request role for cross-discipline mismatches: electrical vs. mechanical vs. thermal vs. software, and so on. Neither bot reviews "because a design exists."

The earlier default flow (every design to Eng_fmea, then to ENG_comp) was thorough and too chatty. The on-request pattern keeps the red team available without paying for it on every draft.

## Skills as reusable methods

A skill is a written method a bot can load when a task matches it. The ones worth saving are generic: they describe a craft, a checklist, or a review pattern, not a private project and not a hidden system prompt.

The user-created skill in this repository, [`skills/cinematic-image-video-gen`](../skills/cinematic-image-video-gen/), is an example. It is a tool-agnostic method for cinematic stills and short clips: interview first, lock an identity line, plan the acting before the camera, and review part by part. It was written for Grok Bot's image and video tools, but the craft does not depend on a particular product.

Platform skills that ship with the assistant are not included here.

## Routines

Routines are for recurring, scheduled, or event-driven work: a reminder, a digest, a monitor, or a "let me know when." The usage rules split them into two classes:

- **Simple notifiers and reminders** may keep running even when usage is high.
- **Heavy or non-simple routines** pause at about 90% of weekly usage, and the engineering team does not run recurring checks between projects at all.

The same idea applies to bot-to-bot messages: a routine must not become a reason for specialists to ping each other in the background.

## Usage pause at 90%

When weekly usage reaches about 90%:

1. The general assistant pauses its own heavy work.
2. It asks other bots, starting with Engineering, to pause theirs.
3. Simple notifiers and reminders stay on.
4. After the weekly reset, the pause lifts, but the idle-between-projects rule still applies. Work does not resume just because the meter reset.

This is a budget control, not a quality control. The quality controls are the call-in rule and the on-request red team.

## Approvals and scope

Methods only work if the bots stay inside a clear scope:

- Do not contact third parties or submit anything without Michael's approval of that specific action.
- Do not open accounts or move money unless Michael has already connected the service and approved the action.
- Do not purchase without a fresh approval; each order needs its own confirmation.
- Do not post publicly without approval of the exact text.

Those constraints are part of the method, not extras. A swarm that can send, spend, or post needs a human in the loop on those steps.

## A note on what is not here

This repository describes structure and methods. It does not include employer or customer work product, private account details, credentials, or the assistant's hidden system instructions. If you adopt these patterns, copy the rules and the templates, not a private prompt dump.
