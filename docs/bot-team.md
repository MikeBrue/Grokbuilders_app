# The bot team

Michael runs 24 Grok Bots and 6 group chats. Eighteen of the bots form an engineering team with a single lead. The remaining six are general-purpose assistants. Grouping by function is Michael's; the counts and reporting lines come from each bot's profile as of December 5, 2026.

Internal identifiers (account IDs, store IDs, UUIDs) are omitted on purpose. What matters here is the shape of the team.

## Org chart

```mermaid
flowchart TB
  Michael((Michael))

  Michael --> GB["Grok Bot"]
  Michael --> ENG["Engineering"]
  Michael --> FIN["Finance"]
  Michael --> NEWS["News"]
  Michael --> VOICE["Voice"]
  Michael --> FLASH["Flash"]
  Michael --> GAME["The Swarm Game Dev"]
  Michael --> TEAMCHAT["Team chat"]

  ENG --> ET["Eng_team"]
  ENG --> FMEA["Eng_fmea"]
  ENG --> THERMO["Eng_thermo"]
  ENG --> MFR["ENG_mfr"]
  ENG --> PHYS["ENG_physics"]
  ENG --> SYS["Eng_sysEng"]
  ENG --> PROG["Eng_program"]

  SYS --> INTEG["Eng_integ"]
  SYS --> COMP["ENG_comp"]
  SYS --> ELEC["Eng_elec"]
  SYS --> CIRC["ENG_circuits"]
  SYS --> DAQ["Eng_signals_daq"]
  SYS --> MECH["Eng_mech"]
  SYS --> NVH["Eng_NVH"]

  MECH --> CAD["Eng_cad"]
  PROG --> DB["Eng_db"]
  PROG --> UX["ENG_ux"]
```

Engineering is the single point of contact for engineering work. Specialists answer to it, not to Michael. Five engineering group chats connect the groups: Core Review, Bridge, Electrical, Mechanical, and Software & Data. Eng_team settles conflicts only on jobs that cross several disciplines.

## Engineering bots

| Bot | Reports to | Role |
| --- | --- | --- |
| Engineering | Michael | Lead and single point of contact for the engineering team |
| Eng_team | Engineering | Arbiter for jobs that cross several disciplines |
| Eng_fmea | Engineering | FMEA analysis and red-team review, on request only |
| Eng_thermo | Engineering | Thermal analysis: heat flow, cooling, and thermal stress |
| ENG_mfr | Engineering | Manufacturing and design-for-test |
| ENG_physics | Engineering | First-principles physics checks on other bots' calculations |
| Eng_sysEng | Engineering | Systems: requirements, architecture, interfaces, and verification planning |
| Eng_integ | Eng_sysEng | Integration: how subsystems connect, including data, communication, and power |
| ENG_comp | Eng_sysEng | Cross-discipline design checks, on request only |
| Eng_elec | Eng_sysEng | Electrical engineering, and the bridge into the electrical group chat |
| ENG_circuits | Eng_sysEng | Circuit design, schematics, and PCB layout |
| Eng_signals_daq | Eng_sysEng | Instrumentation, signal analysis, and data acquisition |
| Eng_mech | Eng_sysEng | Mechanical engineering, and the bridge into the mechanical group chat |
| Eng_NVH | Eng_sysEng | Noise, vibration, and isolation |
| Eng_cad | Eng_mech | CAD, drawings, and 3D-print preparation |
| Eng_program | Engineering | Software for test and automation, and the bridge into the software group chat |
| Eng_db | Eng_program | Databases and test-data storage |
| ENG_ux | Eng_program | UI and UX review of interfaces the team builds |

## General assistants

| Bot | Role |
| --- | --- |
| Grok Bot | General assistant and daily workspace |
| Finance | Personal finance assistant |
| News | News monitoring |
| Voice | Spoken and voice work |
| Flash | Fast, lightweight helper |
| The Swarm "Game" Dev | Game development, including Gambit Swarm |

## Group chats

| Chat | Purpose |
| --- | --- |
| Team | General room for the wider set of bots |
| ENG Core Review | Systems, architecture, and cross-discipline review |
| ENG Bridge | Handoffs between the electrical, mechanical, and software groups |
| ENG Electrical | Electrical, circuits, and instrumentation work |
| ENG Mechanical | Mechanical, thermal, manufacturing, NVH, and CAD work |
| ENG Software & Data | Software, databases, and UI work |

## Counts by function

| Group | Count |
| --- | --- |
| General assistants | 6 |
| Group chats | 6 |
| Systems and integration | 5 |
| Software and data | 3 |
| Analysis (FMEA, physics, thermal) | 3 |
| Electrical | 2 |
| Mechanical and CAD | 2 |
| Lead and arbiter | 2 |
| Manufacturing | 1 |
