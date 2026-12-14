# Real-Time CPU Scheduling on Embedded Platforms

Five scheduling algorithms implemented twice: in Arduino C++ and in ARMv7 assembly. Course projects for Microprocessor and Assembly Language, Amirkabir University of Technology.

**Algorithms:** FCFS, SJF (non-preemptive), Priority (preemptive, lower number is higher priority), EDF, and Round Robin (quantum 2). Both versions record missed deadlines.

## Arduino version (`arduino/`)
- Arduino Uno (ATmega328P), simulated in Proteus
- 16x8 WS2812 LED matrix used as a live Gantt chart (one row per scheduler)
- 20x4 character LCD: task set, scheduler, clock and missed tasks
- Buttons to select one of six task sets and start; external interrupt (INT0) to reset

**Run:** compile `MicroProject1.ino` in the Arduino IDE (requires FastLED and LiquidCrystal), open `MicroProject1.pdsprj` in Proteus, and load the compiled HEX file into the Uno.

## ARMv7 assembly version (`arm-assembly/`)
- Written with macros for task selection, execution and deadline checking
- Round Robin uses a FIFO queue in memory
- Gantt charts and missed deadlines are written to memory arrays

**Run:** open `scheduler.s` in [CPUlator](https://cpulator.01xz.net/) (ARMv7), compile, run, and inspect the `gantt_*` and `missed_*` symbols in the memory view.
