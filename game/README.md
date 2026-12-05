# Gambit Swarm

A reverse tower-defense game built with a specialist Grok Bot ("The Swarm Game Dev") on October 22, 2026. You compose an attacking swarm, program each unit type with a node-graph "brain," and watch the battle run on its own against a tower-defended path.

This folder has two implementations that share share-code formats, so a code from one build can be pasted into the other:

| Path | What it is |
| --- | --- |
| [web/](web/) | Browser prototype (TypeScript, Vite, 88 unit tests) |
| [godot/](godot/) | Godot 4 port (about 11,000 lines of GDScript across 74 files) |

Screenshots used in the application write-up are also in [`docs/images/`](../docs/images/). Additional in-game captures live under `godot/screenshots/`.

## Web prototype

```bash
cd web
npm install
npm run dev        # http://localhost:5173
npm test           # vitest, 88 tests
npm run build
```

See [web/README.md](web/README.md) for the design notes and architecture.

## Godot port

Open `godot/project.godot` in Godot 4. See [godot/README.md](godot/README.md) for the port status, systems list, and what is still stubbed.

## Provenance

Both trees are the project as it existed on this machine, with version-control metadata, generated Godot cache, and scratch debug logs left out. They contained no API keys, tokens, or account secrets on inspection. First-person notes such as "design changes from Michael" in the original READMEs were left as they are.
