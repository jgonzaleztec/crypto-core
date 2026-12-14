// Helpers for the CI simulation tests (fw/ci/*.c).
//
// These are functional tests: they check results (ciphertexts, instruction
// outputs), not performance. Cycle counts are measured by the benchmarks in
// fw/benchmarks/, run by hand with scripts/run-tests.sh.
//
// The tests never touch the UART: they check their own results and report
// through tohost, which ends the simulation right away (startup.S is built with
// UART_DRAIN_ITERS=1). main() returns 0 on PASS, or the number of the CHECK that
// failed; the simulator then prints "*** FAILED *** (exit code = N)" and
// fw/ci/lib.sh shows the matching CHECK(N, ...) line.
//
// Progress markers go to the scratchpad at 0x08000000, for debugging in the
// waveform or with a debugger:
//   word 0  status: CI_RUNNING, CI_PASS or CI_FAIL
//   word 1  last CHECK reached
#ifndef CI_H
#define CI_H

#include <stdint.h>

#define CI_SCRATCH ((volatile uint32_t *)0x08000000UL)
#define CI_RUNNING 0x52554e00u  // "RUN"
#define CI_PASS    0x50415353u  // "PASS"
#define CI_FAIL    0x4641494cu  // "FAIL"

static inline void ci_begin(void) {
    CI_SCRATCH[0] = CI_RUNNING;
    CI_SCRATCH[1] = 0;
}

// Records the check and returns its number from main() if it fails.
#define CHECK(n, cond)                                               \
    do {                                                             \
        CI_SCRATCH[1] = (n);                                         \
        if (!(cond)) { CI_SCRATCH[0] = CI_FAIL; return (n); }        \
    } while (0)

static inline int ci_pass(void) {
    CI_SCRATCH[0] = CI_PASS;
    return 0;
}

#endif
