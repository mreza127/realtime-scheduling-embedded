@==============================================================================
@ Microprocessor and Assembly Project #2 -- Real-Time CPU Schedulers
@==============================================================================

    .syntax unified
    .arm
    .global _start

    .equ MAX_TIME,   16     @ Total simulated time units (0..15)
    .equ NUM_TASKS,  3      @ Number of tasks in the active set
    .equ NONE,       9      @ Identifier for an idle CPU state
    .equ BIG,        255    @ Sentinel maximum value for search loops
    .equ QUANTUM,    2      @ Time quantum for Round Robin scheduling
    .equ QUEUE_CAP,  32     @ Maximum capacity of the Round Robin FIFO queue

@==============================================================================
@ MACROS
@==============================================================================

@ ---- Reset task remaining times to their original burst times ------------
    .macro RESET_REMAINING
    ldr   r4, =burst_arr
    ldr   r5, =remaining_arr
    ldr   r8, [r4, #0]
    str   r8, [r5, #0]
    ldr   r8, [r4, #4]
    str   r8, [r5, #4]
    ldr   r8, [r4, #8]
    str   r8, [r5, #8]
    .endm

@ ---- Select arrived, unfinished task with the minimum sorting key --------
    .macro SELECT_TASK keyarr
    mov   r6, #NONE         @ Initialize choice to NONE
    mov   r10, #BIG         @ Initialize best key to infinity
    mov   r9, #0            @ Loop index i = 0
1:
    cmp   r9, #NUM_TASKS
    bge   2f                @ Exit loop if all tasks evaluated
    ldr   r4, =arrival_arr
    ldr   r8, [r4, r9, lsl #2]
    cmp   r8, r0
    bgt   3f                @ Skip: Task has not arrived yet
    ldr   r5, =remaining_arr
    ldr   r1, [r5, r9, lsl #2]
    cmp   r1, #0
    beq   3f                @ Skip: Task already finished execution
    ldr   r4, =\keyarr
    ldr   r8, [r4, r9, lsl #2]
    cmp   r8, r10
    bge   3f                @ Skip: Key is not strictly lower than best key
    mov   r10, r8           @ Update lowest key found
    mov   r6, r9            @ Update selected task index
3:
    add   r9, r9, #1
    b     1b
2:
    .endm

@ ---- Execute the selected task for one discrete time unit ----------------
    .macro EXECUTE_TASK ganttarr
    ldr   r11, =\ganttarr
    cmp   r6, #NONE
    bne   4f
    mov   r8, #0
    str   r8, [r11, r0, lsl #2]       @ Record 0: CPU is completely idle
    b     5f
4:
    add   r8, r6, #1
    str   r8, [r11, r0, lsl #2]       @ Record Task ID (Index + 1) in Gantt chart
    ldr   r5, =remaining_arr
    ldr   r8, [r5, r6, lsl #2]
    sub   r8, r8, #1
    str   r8, [r5, r6, lsl #2]        @ Decrement remaining burst time
    cmp   r8, #0
    bne   5f
    mov   r6, #NONE                   @ Task finished -> Release CPU
5:
    .endm

@ ---- Check all tasks and log deadline violations instantly at t+1 ---------
    .macro CHECK_ALL_DEADLINES missedarr
    mov   r10, #0                     @ Loop index i = 0
6:
    cmp   r10, #NUM_TASKS
    bge   8f                          @ Exit macro if all tasks checked
    ldr   r5, =remaining_arr
    ldr   r8, [r5, r10, lsl #2]
    cmp   r8, #0
    beq   7f                          @ Skip: Task completed successfully
    ldr   r4, =deadline_arr
    ldr   r9, [r4, r10, lsl #2]
    add   r8, r0, #1                  @ r8 = Absolute time step end (t + 1)
    cmp   r8, r9
    bne   7f                          @ Skip: Current time is not the deadline
    ldr   r4, =\missedarr
    add   r9, r10, #1
    str   r9, [r4, r10, lsl #2]       @ Log Task ID exactly when deadline hits
7:
    add   r10, r10, #1
    b     6b
8:
    .endm

@==============================================================================
@ DATA SECTION
@==============================================================================
    .data
    .align 4

@ ---- Target Task Set Parameters (Task ID = Index + 1) ---------------------
arrival_arr:   .word 0,   1,   2
burst_arr:     .word 4,   3,   2
deadline_arr:  .word 12,  7,   5
priority_arr:  .word 1,   3,   2 

    .align 4
remaining_arr: .word 0, 0, 0

@ ---- Gantt Chart Storage (1 Word per Time Unit, 16 Words Total per Row) ---
    .align 4
gantt_fcfs:     .space MAX_TIME*4
    .align 4
gantt_sjf:      .space MAX_TIME*4
    .align 4
gantt_priority: .space MAX_TIME*4
    .align 4
gantt_edf:      .space MAX_TIME*4
    .align 4
gantt_rr:       .space MAX_TIME*4

@ ---- Deadline Miss Logs (1 Word per Task) ---------------------------------
    .align 4
missed_fcfs:     .word 0, 0, 0
missed_sjf:      .word 0, 0, 0
missed_priority: .word 0, 0, 0
missed_edf:      .word 0, 0, 0
missed_rr:       .word 0, 0, 0

@ ---- FIFO Circular Storage Structure for Round Robin -----------------------
    .align 4
rr_queue: .space QUEUE_CAP*4

@==============================================================================
@ TEXT SECTION
@==============================================================================
    .text
    .align 4

_start:

@==============================================================================
@ ALGORITHM 1: First-Come-First-Served (FCFS) -- Non-Preemptive
@==============================================================================
fcfs_start:
    RESET_REMAINING
    mov   r6, #NONE
    mov   r0, #0                  @ r0 = Simulation clock t

fcfs_loop:
    cmp   r0, #MAX_TIME
    bge   fcfs_end
    cmp   r6, #NONE
    bne   fcfs_have_task
    SELECT_TASK arrival_arr       @ Pick next task only if CPU is idle
fcfs_have_task:
    EXECUTE_TASK gantt_fcfs
    CHECK_ALL_DEADLINES missed_fcfs
    add   r0, r0, #1
    b     fcfs_loop
fcfs_end:

@==============================================================================
@ ALGORITHM 2: Shortest Job First (SJF) -- Non-Preemptive
@==============================================================================
sjf_start:
    RESET_REMAINING
    mov   r6, #NONE
    mov   r0, #0

sjf_loop:
    cmp   r0, #MAX_TIME
    bge   sjf_end
    cmp   r6, #NONE
    bne   sjf_have_task
    SELECT_TASK burst_arr         @ Pick shortest task only if CPU is idle
sjf_have_task:
    EXECUTE_TASK gantt_sjf
    CHECK_ALL_DEADLINES missed_sjf
    add   r0, r0, #1
    b     sjf_loop
sjf_end:

@==============================================================================
@ ALGORITHM 3: Priority Scheduling -- Preemptive
@==============================================================================
priority_start:
    RESET_REMAINING
    mov   r0, #0

priority_loop:
    cmp   r0, #MAX_TIME
    bge   priority_end
    SELECT_TASK priority_arr      @ Evaluate best priority at every time tick
    EXECUTE_TASK gantt_priority
    CHECK_ALL_DEADLINES missed_priority
    add   r0, r0, #1
    b     priority_loop
priority_end:

@==============================================================================
@ ALGORITHM 4: Earliest Deadline First (EDF) -- Preemptive
@==============================================================================
edf_start:
    RESET_REMAINING
    mov   r0, #0

edf_loop:
    cmp   r0, #MAX_TIME
    bge   edf_end
    SELECT_TASK deadline_arr      @ Evaluate closest deadline at every time tick
    EXECUTE_TASK gantt_edf
    CHECK_ALL_DEADLINES missed_edf
    add   r0, r0, #1
    b     edf_loop
edf_end:

@==============================================================================
@ ALGORITHM 5: Round Robin (RR) -- Preemptive, Quantum = 2
@==============================================================================
rr_start:
    RESET_REMAINING
    mov   r0, #0              @ Clock t = 0
    mov   r6, #NONE           @ Running task index = NONE
    mov   r12, #0             @ Remaining time quantum = 0
    mov   r2, #0              @ Queue head pointer = 0
    mov   r3, #0              @ Queue tail pointer = 0

rr_loop:
    cmp   r0, #MAX_TIME
    bge   rr_end

    @ ---- Enqueue all tasks arriving at current time t ----
    mov   r9, #0
rr_enq_loop:
    cmp   r9, #NUM_TASKS
    bge   rr_after_enq
    ldr   r4, =arrival_arr
    ldr   r8, [r4, r9, lsl #2]
    cmp   r8, r0
    bne   rr_enq_next
    ldr   r4, =rr_queue
    str   r9, [r4, r3, lsl #2]        @ Place task index at tail
    add   r3, r3, #1                  @ Advance tail pointer
rr_enq_next:
    add   r9, r9, #1
    b     rr_enq_loop

rr_after_enq:
    @ ---- Dequeue head task if CPU is currently free ----
    cmp   r6, #NONE
    bne   rr_have_current
    cmp   r2, r3
    bge   rr_idle                       @ Jump if queue is empty
    ldr   r4, =rr_queue
    ldr   r6, [r4, r2, lsl #2]          @ Load task index from head
    add   r2, r2, #1                    @ Advance head pointer
    mov   r12, #QUANTUM                 @ Set fresh execution quantum

rr_have_current:
    @ ---- Run the current task for 1 time unit ----
    ldr   r11, =gantt_rr
    add   r8, r6, #1
    str   r8, [r11, r0, lsl #2]         @ Update Gantt chart layout
    ldr   r5, =remaining_arr
    ldr   r8, [r5, r6, lsl #2]
    sub   r8, r8, #1
    str   r8, [r5, r6, lsl #2]          @ Decrement task burst tracking
    sub   r12, r12, #1                  @ Decrement quantum allocation

    @ ---- Process task states post-execution ----
    cmp   r8, #0                               
    bne   rr_check_quantum              @ Check quantum if task is unfinished
rr_finished:
    mov   r6, #NONE                     @ Release CPU since task completed
    b     rr_next_t

rr_check_quantum:
    cmp   r12, #0
    bne   rr_next_t                     @ Continue running if quantum remains
    @ ---- Handle context switch on quantum expiration ----
    ldr   r4, =rr_queue
    str   r6, [r4, r3, lsl #2]          @ Append unfinished task to tail
    add   r3, r3, #1                    @ Advance tail pointer
    mov   r6, #NONE                     @ Reset current CPU holder
    b     rr_next_t

rr_idle:
    ldr   r11, =gantt_rr
    mov   r8, #0
    str   r8, [r11, r0, lsl #2]         @ Mark CPU slot idle in chart

rr_next_t:
    CHECK_ALL_DEADLINES missed_rr       @ Track deadline misses
    add   r0, r0, #1                    @ Step the clock forward
    b     rr_loop
rr_end:

@==============================================================================
@ Simulation Complete
@==============================================================================
halt:
    b     halt