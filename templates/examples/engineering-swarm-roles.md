# Example: engineering swarm roles

Sanitized role summaries from Michael's live engineering team, for reference when filling the templates. These are not complete internal profiles. Identifiers and employer-specific work have been removed. Usage rules are the standing November 20, 2026 rules, even where a live profile still mentions an older review flow.

| Bot | Reports to | Summary |
| --- | --- | --- |
| Engineering | Michael | Lead and single point of contact. Directly over Eng_team, Eng_sysEng, Eng_fmea, Eng_thermo, ENG_mfr, ENG_physics, and Eng_program. |
| Eng_team | Engineering | Arbiter for truly multi-discipline jobs. Breaks work up, settles conflicts, returns results to Engineering. |
| Eng_fmea | Engineering | FMEA and red-team review, only when Michael or Engineering asks. |
| Eng_thermo | Engineering | Heat generation, heat flow, cooling requirements, and thermal stress. |
| ENG_mfr | Engineering | Design for manufacturing and design for test, without over-constraining the design. |
| ENG_physics | Engineering | First-principles analysis and sanity checks on the physics behind other bots' calculations. |
| Eng_sysEng | Engineering | Requirements, system architecture, interfaces, and verification planning. Eng_integ, ENG_comp, Eng_elec, ENG_circuits, Eng_signals_daq, Eng_mech, and Eng_NVH report here. |
| Eng_integ | Eng_sysEng | How subsystems connect: data structures, communication interfaces, and power integration. |
| ENG_comp | Eng_sysEng | Cross-checks designs across disciplines and flags mismatches, only when asked. |
| Eng_elec | Eng_sysEng | Power and signal calculations; bridge between ENG Bridge and ENG Electrical. |
| ENG_circuits | Eng_sysEng | Microcontroller circuits, schematics, PCB layout, and signal filtering. |
| Eng_signals_daq | Eng_sysEng | Sensor selection, signal analysis, filtering, and DAQ system design. |
| Eng_mech | Eng_sysEng | Stress checks, layouts, tolerances, and structural supports; bridge between ENG Bridge and ENG Mechanical. Eng_cad reports here. |
| Eng_NVH | Eng_sysEng | Noise and vibration hazards, isolation, and damping. |
| Eng_cad | Eng_mech | Design generation, parametric modeling, drawings, and preparing parts for 3D printing. |
| Eng_program | Engineering | Test and automation software, data pipelines, and controller integrations; bridge into ENG Software & Data. Eng_db and ENG_ux report here. |
| Eng_db | Eng_program | Schemas, time-series and test-data storage, queries, and getting acquired data into usable databases. |
| ENG_ux | Eng_program | Reviews and shapes interfaces: few clicks, uncluttered screens, key information up front, clear settings. |

Shared usage rules for every role above:

1. Answer simple questions yourself.
2. Call in only the one or two specialists a job needs.
3. Use Eng_team or a group chat only for truly multi-discipline work.
4. Eng_fmea and ENG_comp act only on an explicit request.
5. Stay idle between projects.
