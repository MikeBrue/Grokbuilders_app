# PLC

PLC projects by Michael Brue.

## ctrlX servo test station (`ctrlx-servo/`)

Bosch Rexroth ctrlX PLC Engineering 2.6.1 projects, exported as PLCopen XML (TC6 v2.00) so they can be re-imported into ctrlX PLC Engineering or another IEC 61131-3 tool. The HMI screens were built separately in WebIQ and are not included.

The code uses a layered hardware-abstraction (HAL) design: `Servo_HAL`, `Tool_Hal`, `IndicatorHAL` and `Mod_HAL` wrap the hardware, with cycle and sequence control, recipe handling, temperature and performance limit alarms, EtherCAT drive monitoring, and retained-data files on top.

| File | Date | Notes |
|---|---|---|
| `Copy15.xml`, `Copy15_1.xml` | 2025-04-21 | Full project snapshots |
| `Copy15_2_core_blocks.xml` | 2025-04-21 | Core blocks only: `MainProc`, `Servo_HAL`, `Tool_Hal`, `AutoMan_input` |
| `Copy16.xml` | 2025-04-29 | Adds `SystemStateManager` |
| `torqueVel_HMI_copy7.xml` | 2026-02-25 | Latest: adds a modular layer (`ModularSysProc`, `Mod_HAL`, `Mod_sysIndexer`, `Mod_StepTimer`, `Multi_paramMon`, `StateManager`) |
| `torqueVel_HMI_copy7.export` | 2026-02-25 | Full ctrlX project-tree export of the latest version |
