# Contributing to crypto-core

This guide covers how to propose changes: where each kind of change lives, how to name branches and commits, and what a pull request needs before it can be merged.

## Where changes go

The project spans three repositories. Changes go to the repository that owns the code:

| What you change | Repository and branch |
|---|---|
| AES RTL, model, testbenches (`hw/`), firmware (`fw/`), scripts, docs, CI | [jgonzaleztec/crypto-core](https://github.com/jgonzaleztec/crypto-core), `main` |
| SoC integration: `CryptoSoCConfig`, the Chisel wrapper, `DigitalTop` | [jgonzaleztec/chipyard](https://github.com/jgonzaleztec/chipyard), `crypto-core` |
| `xcry.*` instructions (`ALU.scala`, `IDecode.scala`) | [jgonzaleztec/rocket-chip](https://github.com/jgonzaleztec/rocket-chip), `crypto` |

A change to a fork takes two pull requests. First open one in the fork against its project branch (`crypto-core` or `crypto`). Once it is merged, open a second one in crypto-core that moves the `chipyard` submodule to the new commit (and, for rocket-chip, first moves `generators/rocket-chip` inside the chipyard fork). The crypto-core PR is what runs the SoC simulation, so link the fork PR from it.

`hw/aes128/rtl/` is the canonical AES RTL. The Chipyard fork keeps a copy in `generators/chipyard/src/main/resources/vsrc/`, which is the one the simulator uses. After editing the RTL, run `scripts/check-rtl-sync.sh --fix`, commit the copy in the fork, and update the submodule. The `RTL copy in Chipyard matches hw/aes128/rtl` CI check fails until the two match.

## License of contributions

By opening a pull request you agree that your contribution is released under the repository's license: Apache 2.0 here (see [`LICENSE`](LICENSE) and [`NOTICE`](NOTICE)), and the fork's own license in the Chipyard and rocket-chip forks. Code copied from another project keeps its license: say where it comes from in the pull request and add it to `NOTICE`.

## Branches

`main` is protected: it changes only through pull requests, it cannot be force-pushed or deleted, and the CI checks must pass before merging. By convention, only the repository owner merges into it.

Work on a feature branch created from an up-to-date `main`. Name it `<type>/<short-description>`, in English and kebab-case, with the same types as commits:

```
feat/aes-decrypt
fix/bootloader-icache
ci/sim-tests
docs/contributing
```

Keep each branch to one topic. If `main` moves while your PR is open, rebase on it (`git rebase origin/main`) instead of merging `main` into your branch. Delete the branch once the PR is merged.

## Commits

Write commit messages in English, following [Conventional Commits](https://www.conventionalcommits.org/):

```
<type>(<scope>): <summary in the imperative, lowercase, no final period>

Optional body: what changed and, above all, why. Wrap at 72 columns.
```

| Type | Use it for |
|---|---|
| `feat` | New functionality: hardware, an instruction, a firmware feature, a script |
| `fix` | Bug fixes |
| `test` | New or changed tests (`fw/ci/`, `hw/aes128/tb/`, `hw/aes128/model/`) |
| `docs` | Documentation only |
| `ci` | GitHub Actions workflows and CI-only scripts |
| `refactor` | Restructuring with no change in behavior |
| `build` | Makefiles, toolchain, Chipyard setup |
| `chore` | Anything else (submodule bumps, cleanup) |

Common scopes: `aes` (accelerator RTL/model), `isa` (`xcry.*` instructions), `soc` (Chipyard integration), `fw`, `bootloader`, `sim`, `scripts`. The scope is optional when the change is broad.

Make each commit build and pass the tests on its own. Don't commit generated files: `build/`, ELFs, simulator output and logs are ignored for that reason.

Never commit an absolute path (`/home/...`, `C:\...`, a fixed install directory). Scripts locate the repo relative to themselves, project files use paths relative to the project, and external tools come from environment variables or the `PATH`. Everything must work from any clone, on any machine.

Older history is in Spanish. Everything new (commits, PRs, code comments, docs) is written in English. The original firmware sources in `fw/tests/`, `fw/benchmarks/`, `fw/bootloader/` and `fw/isa-pk/` keep their Spanish comments and UART strings; don't translate them, because the benchmarks must stay unchanged so their cycle counts remain comparable with the thesis.

## Pull requests

1. Push your branch and open a PR against `main`. Give it a Conventional Commits title, like the commits.
2. Describe the change in two sections:
   - **Summary**: what changes and why, with links to related issues or fork PRs.
   - **Test plan**: what you ran locally and its result, as a checklist.
3. **Only the repository owner merges** into `main`. This is a convention, not enforced by GitHub: collaborators can open, review and approve PRs, but leave the merge to the owner. Merging into other branches is up to whoever works on them. A review from someone other than the author is welcome but not required: the reviewer checks that the change does what it says, that tests cover it, and that the docs are up to date. Answer every comment, with a change or with a reply, before merging.
4. The CI must be green (see below). If a check fails, fix it in the same branch; don't merge around it.
5. Merge with a merge commit (the default "Create a merge commit" button), so the branch's commits stay in the history.

[CodeRabbit](https://www.coderabbit.ai) gives PRs an automated first-pass review, configured in `.coderabbit.yaml`. It reviews every non-draft PR automatically; comment `@coderabbitai review` to ask for another pass. Treat its comments like any other review comment.

Keep PRs small enough to review in one sitting. A large change is easier to review as several PRs, each building on the previous one.

### Keep the docs current

If a PR changes how something is built, run or organized, update the docs in the same PR:

- `README.md`: what the project is, layout, quick start, scripts table, CI summary.
- `CLAUDE.md`: commands, conventions and gotchas for Claude Code.
- `docs/GUIDE.md`: the detailed technical guide.
- `docs/ARCHITECTURE.md`: memory and register maps, instruction encodings.

## CI

Every PR runs two workflows:

| Workflow | Checks | Time |
|---|---|---|
| **CI** (`ci.yml`) | AES Python model and RTL testbenches; RTL copy in Chipyard in sync; all bare-metal firmware builds | a few minutes |
| **SoC** (`soc.yml`) | *Build SoC simulator*: installs Chipyard, builds the Verilator simulator and the CI firmware. *Simulate firmware*: runs the functional tests in `fw/ci/` one by one | about 1 h, only when the PR touches `chipyard`, `fw/`, `hw/aes128/rtl/` or `scripts/` |

Before pushing, run what applies to your change:

```bash
scripts/test-aes-standalone.sh       # AES model + testbenches (no Chipyard)
scripts/check-rtl-sync.sh            # RTL copy in sync
make -C fw                           # firmware builds
make -C fw ci && scripts/run-sim-tests.sh   # SoC functional tests (needs scripts/build-sim.sh)
```

### Tests

The CI tests in `fw/ci/` are **functional**: they check that results are correct (ciphertexts, digests, instruction outputs), not how fast they are. To add one, create `fw/ci/<name>.c` using `CHECK(n, cond)` from `fw/ci/ci.h`, and a `fw/ci/<name>.sh` next to it (copy an existing one). `run-sim-tests.sh` and the CI pick it up automatically. Keep tests off the UART so they finish in seconds.

Performance is measured by the benchmarks in `fw/benchmarks/`, which you run by hand with `scripts/run-tests.sh` (see `docs/GUIDE.md`). If a change affects cycle counts, include the before/after numbers in the PR description.
