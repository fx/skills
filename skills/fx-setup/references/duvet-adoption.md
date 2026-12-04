# Duvet Adoption

**This file is the single owner of the duvet adoption procedure.** `fx-setup`
and `fx-upgrade` each offer adoption when the user runs them, and defer here for
every detail. Neither skill restates the steps, and nothing else in this catalog
may describe how to adopt duvet — a second copy is a second thing to drift.

## What adoption buys, and what it costs

[duvet](https://github.com/awslabs/duvet) traces every normative requirement in
`docs/specs/` to the source that implements it, and fails CI when a requirement
has no trace or when the committed snapshot disagrees with the code. The cost is
one annotation per requirement, forever, plus a red check until it lands.

`.duvet/` at the repository root is the whole switch: its existence is what makes
`spec-writer` write specs in duvet mode. That is why the directory is
created only once duvet is verified runnable, and why a failed adoption must be
reported loudly rather than left in place.

## The gate — identical wording in every caller

```bash
repo_root=$(git rev-parse --show-toplevel 2>/dev/null)
if [ -z "$repo_root" ]; then echo "duvet: no repository"
elif [ -d "$repo_root/.duvet" ]; then echo "duvet: adopted"
else echo "duvet: not adopted"; fi
```

The gate is defined at the **repository root**, so the check MUST resolve the
root explicitly. A bare `test -d .duvet` is cwd-relative and reports "not
adopted" for a duvet repo whenever the session's working directory is a
subdirectory — which would offer adoption to a repo that already has it.

**There is no fallback root.** Outside a git repository the gate prints `duvet:
no repository`: offer nothing, and say once that there is no repository root to
adopt at. Testing the working directory in its place would offer to write
`.duvet/`, a CI workflow and a mise pin into a directory nobody called a
repository.

**If `.duvet/` exists, the repo has adopted duvet: do nothing and say nothing.**
Do not re-offer, do not verify, do not nag. An adopted repo is not this
procedure's business.

## The offer

Ask the **adopt-or-not** question once, with `AskUserQuestion`:

```
AskUserQuestion:
  question: "Adopt duvet requirements traceability for this repo? Specs get machine-checked traces to the code implementing them, enforced in CI, at the cost of maintaining one annotation per requirement."
  header: "Duvet"
  options:
    - label: "Adopt duvet"
      description: "Install duvet, confirm which files carry annotations, scaffold .duvet/, bootstrap the snapshot, and wire the CI gate"
    - label: "Not now"
      description: "Change nothing. Specs stay untraced and spec-writer keeps its normal mode"
```

**"Once" scopes the *offer*, not the whole procedure.** On acceptance the steps
below ask further questions where the answer cannot be inferred safely: the
install method when the repo has no mise config (step 1), the `[[source]]`
patterns (step 3b), and keep-or-revert when the repo has no GitHub Actions
workflows (step 6). Each is a decision adoption is not entitled to make for the
user. Callers must therefore describe this as one *or more* questions — a caller
that promises "a single `AskUserQuestion`" is describing a procedure that no
longer exists.

If the user declines, **proceed with the rest of the calling skill normally and
do not raise duvet again during that run.** Nothing is written on a decline —
not a marker file, not a TODO, not a note in `AGENTS.md`.

The offer happens at most once per explicit `/fx-setup` or `/fx-upgrade` run —
never in `fx-setup`'s check mode, and never when another skill loaded it. An
optional tool asked about repeatedly is nagging, and nagging is how a prompt
stops being read.

**Be honest about where that skip ends.** Because a decline writes nothing, it
cannot outlive the run that heard it: the next explicit run offers adoption
again. Do not tell the user, or imply anywhere, that the question is asked
"once, ever" — it is asked at most once **per explicit run**, indefinitely.

That is a deliberate trade, not an oversight. A decline costs one keystroke and
leaves the repo byte-identical; the alternative — a persisted `.duvet-declined`
marker or an opt-out key in some config — is a new file or a new schema invented
here, and inventing config the user never asked for is exactly the change
`fx-setup`'s create-only contract exists to prevent. If per-run recurrence turns
out to be too much, the fix is a durable opt-out designed on purpose. See **Open
questions** at the end of this file; do not improvise one mid-adoption.

Every write below happens only after this approval. That is what keeps adoption
inside `fx-setup`'s create-only contract: the user reviewed the change at the
prompt, so it is not a change made behind their back.

## On acceptance — in this order

**Every duvet command below runs from the repository root.** Resolve it once and
use it throughout:

```bash
repo_root=$(git rev-parse --show-toplevel 2>/dev/null)
[ -n "$repo_root" ] && cd "$repo_root" || { echo "no repository root; adopting nothing" >&2; exit 1; }
```

This is not tidiness. duvet resolves `.duvet/config.toml`, every
`[[specification]] source`, and every `[[source]] pattern` **relative to the
current working directory**, and it does not search upwards. Run from a
subdirectory and duvet reports `Loaded 0 specifications`, writes no snapshot, and
**both `duvet report --ci` and `duvet query -c implementation` exit 0** — a
vacuous pass (verified). Adoption would then report success while the user's
first CI run fails with "Could not read report snapshot". If a step's command is
not shown with `cd "$repo_root"` already applied, it is still subject to this
rule.

**Check every write target before the first write.** Once step 1 has settled
the install method and step 6's branch is known, and before anything is written,
run fx-setup's write-rule check (`adoption.md` § Who gates on what) on every path
adoption will write — the files duvet itself writes are the ones § What duvet
writes lists:

```bash
bash [SKILLS_DIR]/fx-setup/scripts/check-write-target.sh \
  <mise config step 1 edits or creates — omit on the cargo install path> \
  .duvet/config.toml \
  <every path in § What duvet writes> \
  .gitignore \
  <.github/workflows/duvet.yml, or the existing workflow step 6 edits — omit with no GitHub Actions>
```

Check them together rather than step by step: a target refused after step 3
leaves `.duvet/` created and the rest unwritten — the half-adoption below. If it
exits non-zero, abort adoption with nothing written and name every `REFUSED`
path.

### 1. Install duvet

**duvet 0.4.3 needs Rust 1.88 or newer to build, on every install path** — a
newer duvet may raise that floor, so whichever duvet version is pinned, check its
minimum Rust against the toolchain that builds it. Adoption **never changes the
repo's own Rust pin** — a `rust` key in its mise config, or a
`rust-toolchain.toml` / `rust-toolchain` file — because that pin governs the
project's own build, which is not adoption's to move. So **every `cargo install`
of duvet names its toolchain and its version** — locally and in CI, whatever
the repo pins — and never builds with whichever Rust the repo or the machine
happens to resolve, which may be below the minimum:

```bash
rustup toolchain install 1.97.1 --profile minimal
cargo +1.97.1 install duvet --version 0.4.3 --locked
```

Written generally, every install instruction this procedure writes or reports
uses exactly this form:
`cargo +<rust-ver> install duvet --version <v> --locked`. `--version <v>`
without an operator installs exactly that version; dropping it installs the
latest release, not the one CI pins. `cargo +<rust-ver>` outranks both a `rust-toolchain.toml` and `RUSTUP_TOOLCHAIN`
(verified; mise exports `RUSTUP_TOOLCHAIN` for its `rust` pin), so the repo's
pin stays as it is and keeps governing everything else. `<rust-ver>` defaults to
`1.97.1` — any exact version at or above duvet's minimum works — and it is the
same version step 6's CI job installs, so keep the two in step.

**If the repo has a mise config**, pin duvet in its `[tools]` table — merging into
the one that is already there, or adding the table if the config has none.

Check every path mise actually honours, not just the two obvious ones — a repo
using any of these has a mise config, and offering it a competing root
`mise.toml` would create a second config where one already works (all verified
loaded by mise):

```bash
for p in mise.toml mise.local.toml .mise.toml .mise.local.toml \
         mise/config.toml mise/config.local.toml \
         .mise/config.toml .mise/config.local.toml \
         .config/mise.toml .config/mise/config.toml .config/mise/config.local.toml; do
  test -f "$repo_root/$p" && echo "mise config: $p"
done
```

Prefer the non-`.local.toml` file when both are present: `*.local.toml` is
conventionally gitignored and per-developer, so a pin placed there does not reach
CI or other contributors.

These are the two keys to add — `rust` only where the repo pins no Rust at all,
as the bullets below set out:

```toml
rust = "1.97.1"
"cargo:duvet" = "0.4.3"
```

**Where they go depends on whether the file already has a `[tools]` table. Check
first, then follow exactly one branch:**

```bash
grep -n '^\[tools\]' "$repo_root/<config>"
```

**Branch A — the file already has a `[tools]` table** (the grep matched). Insert
the two keys as lines *under the header that is already there*. Do **not** write
a second `[tools]` header.

```toml
[tools]
node = "22.14.0"          # already there — untouched
rust = "1.97.1"           # added
"cargo:duvet" = "0.4.3"   # added
```

**Branch B — the file has no `[tools]` table** (the grep matched nothing). **Add
one.** A mise config of only `[env]`, `[tasks]`, and/or `[settings]` is perfectly
legal and common, so this branch is not an edge case. Append the header with the
two keys under it:

```toml
[env]
FOO = "bar"               # already there — untouched

[tools]                   # added, header included
rust = "1.97.1"
"cargo:duvet" = "0.4.3"
```

A file that has only `[tools.<name>]` sub-tables and no bare `[tools]` is also
branch B: adding a `[tools]` header alongside `[tools.node]` is valid TOML and
mise loads both (verified).

**Never write the keys with no `[tools]` header above them.** Both ways of
getting that wrong are verified against mise 2026.7.10, and neither is
recoverable by later steps:

- **Appended at the end of a file whose last table is, say, `[tasks.hello]`,** the
  keys parse as *fields of that table*. mise rejects the entire config —
  ``unknown field `rust`, expected one of `description`, `alias`, …`` — and exits
  1, loading no tools at all.
- **Placed at true top level, above every header,** mise warns `unknown field …:
  rust` and **silently ignores the pin**: `mise ls --current` shows `rust`
  resolved from the global `~/.config/mise/config.toml`, not from the repo. Step 1
  becomes a no-op and adoption then aborts at step 2 with a confusing "duvet does
  not run".

**Never write a second `[tools]` header** when one already exists, either. Two
`[tools]` tables is a TOML parse error — mise reports `TOML parse error at line
N … duplicate key` — after which mise loads **no tools at all** for the repo,
so adoption would break every unrelated tool the project pins. Verified.

- **If `rust` is already pinned, leave it exactly as it is** and add only
  `"cargo:duvet"`. A second `rust` key in the same table is the same
  duplicate-key parse error, and *overwriting* the existing pin is a change to a
  config value that is already set — forbidden by `fx-setup`'s create-only
  contract (see its "fx-setup MAY / MUST NOT" table). The repo's own pin is not
  adoption's to relitigate.
- **If the repo pins Rust in a `rust-toolchain.toml` or `rust-toolchain` file
  instead, add no `rust` key either.** mise exports `RUSTUP_TOOLCHAIN` for a
  `rust` key, and that outranks the file (verified), so the key would silently
  move the whole project's Rust for every mise user.
- **If the repo's Rust pin — either kind — is below duvet's minimum (1.88 for
  0.4.3), do not take the mise path.** mise can build `cargo:duvet` only under
  the repo's own Rust, which is too old for it, and the one fix that keeps mise —
  raising the pin — is not adoption's to make. Add nothing to the mise config,
  and ask:

  ```
  AskUserQuestion:
    question: "This repo pins Rust <pin>, below the 1.88 that duvet <v> needs, and adoption never changes that pin. Install duvet with an explicit toolchain instead? Your mise config and Rust pin stay as they are."
    header: "Install"
    options:
      - label: "cargo +<rust-ver> install"
        description: "rustup toolchain install <rust-ver>, then cargo +<rust-ver> install duvet --version <v> --locked. Nothing in the repo changes; duvet's version is pinned in-repo only by the CI workflow step 6 writes — and by nothing if the repo has no GitHub Actions"
      - label: "Abort adoption"
        description: "Change nothing and continue without duvet"
  ```

  On the first answer, continue on the `cargo install` path with the explicit
  toolchain shown at the top of this step.
- **If `"cargo:duvet"` is already pinned, leave that pin exactly as it is too and
  continue adoption** — identical rule, identical reasoning. The repo's own duvet
  pin is no more adoption's to relitigate than its `rust` pin, and blocking here
  would mean a repo that already pins and runs duvet can never adopt. If the
  pinned version is old enough to matter, say so in the final report; do not
  change it and do not stop.
- **If an existing `"cargo:duvet"` pin is not an exact `X.Y.Z` version** —
  `latest`, a prefix such as `"0.4"`, a range — still leave it exactly as it is,
  but **never carry its value into CI**: `--version 0.4` floats, which is the
  drift these pins exist to prevent. Settle this before anything is written. If
  step 6 will write or edit a workflow (the repo has GitHub Actions), report the
  floating pin and ask for the exact duvet version CI installs instead, proposing
  the one mise resolves the pin to today (`mise ls --current --json`, that tool's
  `version` field). An existing `rust` pin needs no such question, floating or
  not: CI never takes its Rust from the repo (step 6).

  ```
  AskUserQuestion:
    question: "<config path> pins cargo:duvet = \"<value>\", which is not an exact version, so CI cannot install it reproducibly. Which exact duvet version should the CI job install? Your pin stays as it is."
    header: "CI pin"
    options:
      - label: "Use <resolved X.Y.Z>"
        description: "The version mise resolves your pin to today. CI pins it; your own pin keeps floating, so local runs can drift from CI until you pin it yourself"
      - label: "Let me specify"
        description: "Name the exact version CI should install"
      - label: "Abort adoption"
        description: "Change nothing"
  ```

  The answer is the version step 6 installs and the report names — never the
  pin's own value. With no exact version, abort adoption with nothing written:
  writing the workflow from a floating pin is the failure this rule exists to
  stop. Without GitHub Actions there is no CI copy, so do not ask; name the
  floating pin in the final report.

Then run `mise install` from `$repo_root`.

- The `cargo:` prefix is **required**. duvet is not in mise's registry, so a
  plain `mise use duvet` does not resolve. `cargo:duvet` goes through mise's
  cargo backend and works (verified installing 0.4.3).
- `rust` is added, where the repo pins no Rust, because that backend needs a
  cargo toolchain — one at or above duvet's minimum (1.88 for 0.4.3).
- **Every version adoption writes is exact — never `latest`.** `latest` would let one
  contributor regenerate the snapshot with a different duvet than CI verifies it
  with; a floating `rust` reintroduces that one level down. `1.97.1` is a
  placeholder for a current stable — substitute the version the repo actually
  wants, at or above duvet's minimum, but substitute *a version*.
- **CI installs this same duvet version** (step 6) — or, for a floating existing
  pin, the exact version chosen for it above — for the same reason: a
  snapshot regenerated with one duvet and verified with another fails with no
  change in the specs. CI's Rust is its own exact pin, never the repo's: the
  toolchain only builds duvet, and does not change what it reports.

**If no mise config exists at any of those paths**, do not assume — ask. The
Rust-pin rules above bind a created `mise.toml` too: no `rust` key where a
toolchain file pins Rust, and where that pin is below duvet's minimum, drop the
"Create mise.toml" option and offer only the `cargo install` path.

```
AskUserQuestion:
  question: "This repo has no mise config. How should duvet be installed?"
  header: "Install"
  options:
    - label: "Create mise.toml"
      description: "Minimal mise.toml pinning cargo:duvet (and rust, where the repo pins none). Reproducible for every contributor, but introduces mise to a repo that does not use it"
    - label: "cargo install"
      description: "rustup toolchain install 1.97.1, then cargo +1.97.1 install duvet --version 0.4.3 --locked — an explicit Rust at or above duvet's 1.88 minimum, whatever the repo pins. No new tooling, but no mise pin: the version is pinned in-repo only by the CI workflow step 6 writes — and by nothing if the repo has no GitHub Actions — so contributors must match it by hand or regenerate the snapshot inconsistently"
    - label: "Abort adoption"
      description: "Change nothing and continue without duvet"
```

### 2. Verify duvet actually runs — before writing anything else

```bash
cd "$repo_root" && duvet help >/dev/null && echo "duvet: runnable"
```

**Do not use `duvet --version` or `duvet -V`.** duvet 0.4.3 has no version flag:
its CLI requires a subcommand (`init|extract|report|query|merge|help`), so both
forms print `error: unexpected argument '--version' found` and **exit 2** on a
perfectly working install (verified). Using either as the gate makes step 2 fail
for every user, and because a failed step 2 aborts adoption, every adoption would
stop here with step 1 already done — including its `[tools]` edit, on the mise
path. `duvet help` exits 0; so does
`duvet report --help` if a subcommand-level check is wanted.

If the binary is not on `PATH`, try `"$HOME/.cargo/bin/duvet" help` (the
`cargo install` path) or `mise exec -- duvet help` (the mise path) — the same
valid invocation, just differently located.

**Whichever form succeeds here is `$duvet` for every later duvet call in this
procedure.** Record it and write it in place of `duvet`, as text, in every later
call — step 4's bootstrap, and any re-run or re-verification you do afterwards,
each through § What duvet writes' guarded command when it writes. Never call it
through an unquoted `$duvet`: zsh does not word-split it, so `mise exec -- duvet`
becomes one missing command name.

```bash
duvet                          # or "$HOME/.cargo/bin/duvet", or mise exec -- duvet
```

No later step may fall back to a bare `duvet`. On the mise path in a
non-interactive shell there is no bare `duvet` on `PATH`, so verification would
pass and step 4 would die with command-not-found — *after* step 3 created
`.duvet/config.toml`, leaving `spec-writer` in duvet mode with no
snapshot. That is precisely the half-adopted state this ordering exists to avoid.

There are exactly two exceptions, and both are text written *for somewhere else* —
neither is this procedure running a command:

1. **The CI workflow** in step 6 deliberately calls a bare `duvet`: its
   install step puts `~/.cargo/bin` on the runner's `PATH`, so `$duvet` — a path
   or `mise exec` prefix valid only on this machine — must **not** be
   substituted there.
2. **The regeneration comment** in the `.duvet/config.toml` header written in
   step 3e, for the same reason: it is instructions for every future
   contributor on every machine, so pinning it to this machine's `$duvet` would
   be wrong. Because a bare `duvet` is not universal either, that comment names
   the `mise exec -- duvet` and `~/.cargo/bin/duvet` forms alongside it, so a
   contributor in a non-activated shell is not left with command-not-found from
   the one command the config tells them to run.

**Then confirm `$duvet` is the exact duvet version step 1 settled — the one
step 6's CI job installs.** This is the version check every local duvet run
before a commit depends on. A snapshot written by one duvet and verified by
another can fail CI with no change in the specs, and a floating existing pin
(step 1) can resolve locally to a different version than the one chosen for CI.
duvet cannot report its own version (above), so read it from the install that
owns the binary: `cargo install` and mise's cargo backend both record it under
the install root, and `cargo install --list --root` prints it (verified for
both):

```bash
bin=$(mise which duvet) && root=$(dirname "$(dirname "$bin")") && cargo install --list --root "$root" | grep -qxF 'duvet v0.4.3:' && echo "duvet: 0.4.3"
```

- **Resolve `bin` from step 2's form:** `mise which duvet` for
  `mise exec -- duvet`; the literal path for `"$HOME/.cargo/bin/duvet"`;
  `command -v duvet` for a bare `duvet`, unless that lands in mise's `shims/`
  directory, which holds no install record — use `mise which duvet` there.
- **Substitute the exact version** for both `0.4.3`s. Where `cargo` is not on
  `PATH`, prefix it the way step 2's form prefixes duvet (`mise exec -- cargo`).
- **No line printed means stop** — a different version, or a read that failed
  or found no `duvet v<x>:` line. Write nothing further. Report the version
  `$duvet` runs (`cargo install --list --root "$root"`), or that it could not be
  read; the version CI pins; and the command that installs that one —
  `cargo +<rust-ver> install duvet --version <v> --locked` (step 1) — then
  re-run adoption once
  step 2's form runs it. Never bootstrap with a different version.
- **The one case with nothing to compare** is step 1's floating `cargo:duvet`
  pin in a repo with no GitHub Actions: nothing pins an exact version, so read
  the version instead of matching it, and that is the `<v>` the config header
  (step 3e) names.

**If duvet does not run, or is not the version CI pins, ERROR and stop.** Report the command that failed, its
output, and exactly what exists so far. There is **no `.duvet/` at all** at this
point on either path, so `spec-writer` is unaffected. What there is to
revert depends on the install path step 1 took, and the report must name the one
that applies:

- **mise path** — the `[tools]` entries added to `<mise config path>` are the only
  change; reverting means removing them (and the `[tools]` header too, if step 1's
  branch B created it).
- **`cargo +<rust-ver> install duvet --version <v> --locked` path** — **nothing in the repo was modified at
  all.** No mise config was touched, so there is nothing to revert; only the
  machine-local binary was installed. Do not tell the user to undo a mise edit
  that does not exist.

Do not continue to step 3 hoping it resolves itself.

### 3. Establish the source patterns, then scaffold `<root>/.duvet/config.toml`

#### 3a. Adoption MUST write at least one `[[source]]` block

**A config with no `[[source]]` stanza can never pass `duvet query -c
implementation`, no matter how correctly anyone annotates.** duvet only scans
files matched by a `[[source]] pattern`; with none, it parses zero annotations, so
every requirement is "Not implemented".

Verified end to end: a repo with a registered `[[specification]]` and a correctly
annotated source file reports `Not implemented: 1 / Overall: ✗ FAIL` (exit 1)
with no `[[source]]`; adding `[[source]] pattern = "src/**/*.rs"` and nothing else
flips the identical repo to `Fully implemented: 1 / Overall: ✓ PASS` (exit 0).

The consequence of shipping without one is delayed, not absent: adoption looks
clean because a spec-less repo passes vacuously, and then the **first spec that
lands turns the CI gate permanently red**, unfixable by annotating. `spec-writer`
does not rescue this — it only *reports* `[[source]]` gaps, it never supplies
them. So establishing the patterns is adoption's job, and adoption is not complete
without it.

#### 3b. Infer candidate patterns, then confirm them with the user

An inferred-but-wrong pattern is as bad as no pattern — it matches nothing, and
the failure looks identical. So infer, then **ask**.

Infer from the languages actually present at `$repo_root` (detect by manifest and
by extension census; do not guess from the repo name):

| Signal at root | Candidate pattern | `comment-style` needed? |
|---|---|---|
| `Cargo.toml` | `src/**/*.rs` | no — `//=`/`//#` are duvet's defaults |
| `go.mod` | `**/*.go` | no — `//` |
| `package.json`, `tsconfig.json` | `src/**/*.ts`, `src/**/*.tsx`, `src/**/*.js` | no — `//` |
| C/C++/Java/Kotlin/Swift/Scala sources | e.g. `src/**/*.java` | no — `//` |
| `pyproject.toml`, `setup.py`, `*.py` | `src/**/*.py` | **yes** — `{ meta = "#=", content = "#%" }` |
| `Gemfile`, `*.rb` | `**/*.rb` | **yes** — `#` |
| Shell scripts, `.github/workflows/*.yml` | `.github/workflows/*.yml` | **yes** — `{ meta = "#=", content = "#%" }` |
| Markdown that *is* the implementation (prompt/skill/policy docs) | e.g. `**/*.md` | **yes** — `{ meta = "duvet=", content = "duvet#" }`, block form only (see 3d) |

Then confirm with `AskUserQuestion`. Offer the inferred patterns as the default
option, an "edit these" option, and an abort — and put the concrete patterns in
the option descriptions so the user is approving strings, not a category:

```
AskUserQuestion:
  question: "Which files will carry duvet annotations? duvet only scans files matching a [[source]] pattern, and a config with none can never pass the CI gate once a spec lands."
  header: "Sources"
  options:
    - label: "Use inferred"
      description: "<list the exact inferred patterns and comment styles, one per line>"
    - label: "Let me specify"
      description: "Ask for the patterns instead of inferring them"
    - label: "Abort adoption"
      description: "Change nothing. Better than a config that cannot pass"
```

**If the user cannot or will not name a pattern, abort adoption.** Nothing under
`.duvet/` exists yet — 3e has not run — so the only thing to revert is step 1's
install edit *if it took the mise path*, and nothing at all if it took
`cargo install`; name whichever applies and stop. Writing `.duvet/` without a `[[source]]` is worse
than not adopting at all: it flips `spec-writer` into duvet mode *and* guarantees
the gate fails later.

**More than one block is normal, and often necessary.** One `[[source]]` per
distinct comment syntax — `comment-style` is per-block, not global, so languages
with different comment characters cannot share one. A repo that annotates both
CI workflows and markdown prompt documents is the worked example: it needs
**two** blocks, one for `.github/workflows/*.yml` with `{ meta = "#=", content =
"#%" }` and one for `skills/**/SKILL.md` with `{ meta = "duvet=", content =
"duvet#" }`.
Verified: a two-block config with those two distinct styles reports
`Fully implemented: 2 / Overall: ✓ PASS`, both commands exit 0.

#### 3c. `type` on a `[[source]]` block

Omit `type` and each annotation declares its own, defaulting to `implementation`.
Set `type = "implication"` on a block only when *every* citation under that
pattern is satisfied-by-construction — a CI assertion that both enforces and
verifies an invariant, or a rule whose only implementation is the prompt sentence
stating it. `duvet query -c implementation` counts `implementation`,
`implication`, and `exception`, so `implication` passes the gate; `type = "test"`
alone does **not**, and would report every requirement as unimplemented.

#### 3d. Markdown sources need the block-comment form

Markdown has no line-comment syntax, so citations live inside HTML comments, and
**the `<!--` and `-->` delimiters MUST sit on their own lines**:

```markdown
<!--
duvet= docs/specs/<spec>/index.md#<section>
duvet# The exact requirement text.
-->
```

duvet reads the whole line following the meta prefix, so a single-line
`<!--= ... -->` folds the closing delimiter into the value and fails to parse.
That is also why the prefixes are `duvet=`/`duvet#` rather than the `//=`/`//#`
defaults: inside an HTML comment a bare `//` is indistinguishable from prose.

#### 3e. Write the config

Create it with exactly this content — a header comment documenting regeneration,
the schema pin, the confirmed `[[source]]` block(s), and the two reports:

```toml
# Regenerating the snapshot
# -------------------------
# `.duvet/snapshot.txt` is committed and `duvet report --ci` fails whenever the
# re-derived report disagrees with it. After editing a spec or any annotation,
# regenerate from the REPOSITORY ROOT with:
#
#     (root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" && for p in .duvet .duvet/config.toml .duvet/reports .duvet/reports/report.json .duvet/reports/report.html .duvet/snapshot.txt .duvet/requirements; do if [ -L "$p" ]; then echo "refusing: $p is a symlink" >&2; exit 1; fi; done && rm -rf .duvet/requirements && duvet report)
#
# The loop lists this config file and duvet's default output paths, which this
# config uses. If you change a [report.*] path below, add it and its parent
# directories to the loop, reading it from this file only while neither the file
# nor .duvet is a symlink. It must stay relative and inside the repository, with
# no `..` segment and only the characters A-Za-z0-9._/- : any other path is
# refused, not guarded.
#
# If `duvet` is not on your PATH, substitute the invocation your install
# provides — `mise exec -- duvet report` when this repo pins cargo:duvet with
# mise and the shell is not activated, or `~/.cargo/bin/duvet report` after a
# `cargo +<rust-ver> install duvet --version <v> --locked`. Use duvet <v>, the
# version CI pins: a snapshot written by another version can fail `--ci`
# unchanged.
#
# The loop is not decoration. duvet writes through a symlink at any path it
# writes, sending the snapshot or a report wherever the link points, and it
# reads this config through a symlink too, so a linked config can name output
# paths the loop never lists. The command refuses a symlink at this file, at
# each output path and at their parent directories before anything is removed
# or written.
#
# The `cd` is not decoration either. duvet resolves this config, every specification
# source, and every source pattern relative to the current working directory and
# never searches upwards, so the same command run from a subdirectory loads 0
# specifications, writes no snapshot, and still exits 0 — a silent no-op that
# looks like success.
#
# The `rm -rf` is not optional either. `duvet report` writes one TOML file per
# current spec section into `.duvet/requirements/` and never deletes stale ones,
# so renaming or removing a requirement heading leaves an orphan TOML behind.
# That orphan makes duvet fail locally with `missing section "..."` while CI —
# which runs from a fresh checkout, where `.duvet/requirements/` is gitignored —
# passes. Deleting the directory first keeps local and CI results identical.

'$schema' = "https://awslabs.github.io/duvet/config/v0.4.0.json"

# No [[specification]] entries yet: this repo has no traced specs. spec-writer
# reports the stanza to add for each new spec — `source` plus a MANDATORY
# `format = "markdown"`, without which duvet applies its default IETF parser and
# silently extracts zero requirements.

# Files that may carry annotations. At least one block is MANDATORY: duvet parses
# annotations only from matched files, so a config without one reports every
# requirement as "Not implemented" and can never pass `duvet query -c
# implementation`. One block per distinct comment syntax — `comment-style` is
# per-block, so add a block per language, not a pattern per language. Replace the
# example below with the pattern(s) confirmed at adoption time.
[[source]]
pattern = "src/**/*.rs"

[report.snapshot]
enabled = true
path = ".duvet/snapshot.txt"

[report.json]
enabled = true
path = ".duvet/reports/report.json"
```

**Substitute `<v>` in the header with the exact duvet version step 1 settled** —
the one CI installs where there is a workflow, the version mise resolved where a
floating pin has none — never a non-exact pin value. **Substitute
`<rust-ver>` with the exact Rust step 6's job installs** (default `1.97.1`), at
or above duvet's minimum. On
the `cargo install` path in a repo with no GitHub Actions, that comment is the
only place in the repository that names the version.

**Write no `[[specification]]` entries.** The repo has no specs yet, and
`spec-writer` reports one stanza per spec as they are written. `[[source]]` is the
opposite case: it is not per-spec, nothing else supplies it, and its absence is
unrecoverable-by-annotation — which is why it is settled here.

This step is the point of no return for tooling behaviour: the moment `.duvet/`
exists, `spec-writer` switches to duvet mode.

### 4. Bootstrap the snapshot

Run this only once step 2's version check has passed — never bootstrap with any
other duvet. It is § What duvet writes' guarded command — it writes `.duvet/snapshot.txt`, the
reports and `.duvet/requirements/` — then verify, in the same command so nothing
can replace a freshly written file in between:

```bash
(root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" && for p in .duvet .duvet/config.toml .duvet/reports .duvet/reports/report.json .duvet/reports/report.html .duvet/snapshot.txt .duvet/requirements; do if [ -L "$p" ]; then echo "refusing: $p is a symlink" >&2; exit 1; fi; done && rm -rf .duvet/requirements && duvet report && duvet report --ci)   # must exit 0
```

Substitute step 2's form for each `duvet` word, as § What duvet writes says.

Both matter. An unsubstituted `duvet` here breaks the mise install path (step 2),
and running from anywhere but `$repo_root` makes both commands exit 0 without writing
a snapshot — so this step would "succeed" while leaving the repo in exactly the
broken state it exists to prevent. Verify `<root>/.duvet/snapshot.txt` actually
exists before moving on.

**Bootstrapping is mandatory, not optional.** On a repo with no snapshot,
`duvet report --ci` exits 1 with "Could not read report snapshot. This is
required to enforce CI checks." — so skipping this step guarantees the user's
first CI run fails.

A bootstrapped **empty** snapshot is valid and expected here: with no
specifications configured, `duvet report` writes a 0-byte `snapshot.txt`, after
which both `duvet report --ci` and `duvet query -c implementation` exit 0.
Adoption on a spec-less repo is clean.

Note that this same emptiness is why step 3a matters: a spec-less repo passes with
*or* without a `[[source]]` block, so this step cannot detect a missing one.

### 5. Gitignore the regenerated artifacts

Append to `<root>/.gitignore` (create it if absent). Root-qualify the path like
every other step here — an unqualified `.gitignore` run from a subdirectory
creates e.g. `docs/.gitignore`, which does not cover `<root>/.duvet/`:

```gitignore
# Duvet generated artifacts. Both are re-derived from the specs on every
# `duvet report`, so committing them would duplicate the spec text and let it
# drift. The snapshot at .duvet/snapshot.txt IS committed — it is what
# `duvet report --ci` verifies against.
.duvet/reports/
.duvet/requirements/
```

**`.duvet/snapshot.txt` MUST be committed.** It is the CI gate's reference; an
ignored snapshot makes `--ci` fail on every fresh checkout.

### 6. Wire CI

**If `<root>/.github/workflows/` exists**, add the job below. Prefer creating a
new `.github/workflows/duvet.yml` over editing an existing workflow — creation
stays inside `fx-setup`'s contract, and a standalone job is easier to name
as a required check. If the repo has one obvious checks workflow and the user
wants the job there instead, adding it there is equally correct, but say in the
report that an existing workflow was modified.

```yaml
name: Requirements traceability

on:
  pull_request:
  push:
    branches: [main]

permissions:
  contents: read

jobs:
  duvet:
    name: Requirements traceability
    # A specific image label, not `ubuntu-latest`: no floating ref may be
    # reachable from this workflow.
    runs-on: ubuntu-24.04
    steps:
      - name: Checkout
        uses: actions/checkout@3d3c42e5aac5ba805825da76410c181273ba90b1 # v7.0.1
        with:
          persist-credentials: false

      # Installed directly rather than through the awslabs/duvet action, which
      # internally uses a floating third-party action tag and installs the
      # floating `stable` toolchain. Every version is pinned here: rustup
      # installs the pinned Rust (duvet 0.4.3 needs >= 1.88), and `cargo +1.97.1`
      # builds with it whatever the repo's own toolchain file pins; `--version`
      # pins duvet itself, and `--locked` pins its dependency tree to the
      # crate's published Cargo.lock. Keep the Rust version in step with the
      # duvet version.
      - name: Install duvet
        run: |
          rustup toolchain install 1.97.1 --profile minimal
          cargo +1.97.1 install duvet --version 0.4.3 --locked
          echo "$HOME/.cargo/bin" >> "$GITHUB_PATH"

      # The actual coverage gate. `duvet report --ci` only diffs the committed
      # snapshot — duvet skips its own coverage enforcement whenever a snapshot
      # path is configured — so without this step a requirement with no citing
      # annotation would pass CI unnoticed.
      - name: Verify every requirement is implemented
        run: duvet query -c implementation

      # Re-derives the report and diffs it against the committed snapshot,
      # failing if annotations and .duvet/snapshot.txt disagree.
      - name: Verify requirement coverage snapshot
        run: duvet report --ci
```

- **Take duvet's version from step 1, and only an exact one.** `0.4.3` stands
  for the exact `cargo:duvet` version step 1 settled: a pin it wrote, an existing
  exact pin, the version the user chose for a floating existing pin, or — on the
  `cargo install` path, where the repo pins none and this workflow becomes its
  only pin — the version step 1 installed. Never a non-exact value.
- **The job's Rust is its own, never the repo's.** `1.97.1` is a concrete Rust at
  or above duvet's minimum (1.88 for 0.4.3); keep it, or substitute another exact
  version that meets the minimum, and keep it in step with the duvet version —
  a duvet upgrade that raises the floor needs this raised with it. **Never copy
  the repo's own Rust pin here**, and never change that pin: a repo pinned below
  the minimum would hand the job a toolchain that cannot build duvet, while
  `cargo +<rust-ver>` outranks a `rust-toolchain.toml` (verified), so the job builds
  with its own pin whatever the repo pins. Never a floating channel (`stable`,
  `latest`, `nightly`) either, and never the image's preinstalled Rust, which
  changes whenever the image does.
- **Never reach a floating ref.** Pin every `uses:` to a full commit SHA with its
  tag in a comment — resolve a tag with `gh api
  repos/<owner>/<action>/commits/<tag> --jq .sha` — and pin `runs-on` to an image
  label. Do not use the `awslabs/duvet` action: it runs a third-party action by
  floating tag and installs the floating `stable` Rust, neither of which its own
  ref pins.
- **`main` in the `push` trigger is a placeholder** — substitute the repo's
  actual default branch (`gh repo view --json defaultBranchRef -q
  .defaultBranchRef.name`), the same way step 1's versions are substituted. The
  `pull_request:` trigger is branch-agnostic, so the merge gate is correct either
  way; a wrong `push` branch fails silently instead, dropping snapshot-drift
  verification for direct pushes to the default branch on any repo that is not on
  `main`.
- **Both commands are needed.** `duvet report --ci` does not check coverage when
  a snapshot is configured; `duvet query -c implementation` is the real coverage
  gate.
- **Install time is a build, not a download.** `cargo install` compiles duvet on
  every run. A cache step would be another `uses:` to SHA-pin; add one only if
  the repo wants the speed.
- A new job is not a **required** check until branch protection says so. Report
  that, since an unrequired duvet job blocks nothing.
- **The duvet steps carry no symlink guard, by design** — the template's
  GitHub-hosted runner, read-only `permissions` and `persist-credentials: false`
  are what make that safe (§ What duvet writes). Keep all three. On a
  self-hosted runner, or if the job gains write permissions or secrets, add the
  guarded loop before the duvet steps.
- Both run steps rely on the default working directory being the checkout root.
  If the job is added to a workflow that sets a `working-directory` default, or
  the repo is checked out into a subpath, set `working-directory` on these two
  steps to the repo root explicitly — otherwise they exit 0 having loaded 0
  specifications and the gate enforces nothing.

**If the repo uses other CI, or none**, do not guess at its config — and do not
quietly finish either. This branch ends with `.duvet/` created and
`spec-writer` in duvet mode with **nothing enforcing traces**: the
half-adoption hazard below, reached by design rather than by failure. It is not
adoption's call to leave a user there silently.

Report the two commands — `duvet query -c implementation` and `duvet report --ci`
— say they must run on every pull request from the repository root, and that
`.duvet/snapshot.txt` has to be in the checkout for `--ci` to work. **On the
`cargo install` path, also say that nothing in the repo pins duvet's version**,
and name the one to install everywhere, with the versions step 1 installed:
`cargo +<rust-ver> install duvet --version <v> --locked`. Then get an explicit
decision:

```
AskUserQuestion:
  question: "No GitHub Actions workflows found, so nothing will enforce duvet traces. .duvet/ has been created, which already makes spec-writer require an annotation per requirement — with no CI gate checking them. Keep it?"
  header: "No CI"
  options:
    - label: "Keep, I'll wire CI"
      description: "Leave .duvet/ in place. Specs get stricter now; you add `duvet query -c implementation` and `duvet report --ci` to your CI yourself"
    - label: "Revert adoption"
      description: "Delete .duvet/, undo the .gitignore entries<, and undo the [tools] edits in <mise config path> — include this clause ONLY if step 1 took the mise path>. spec-writer returns to its normal mode"
```

**That description is conditional, like the report lines.** On the `cargo install
duvet --version <v> --locked` path no mise config was edited, so offering to "undo the mise
edits" names a change that does not exist; drop the clause and revert only
`.duvet/` and the `.gitignore` entries. The installed binary is machine-local and
outside the repo either way — reverting adoption does not require uninstalling it.

Do not report success on the "keep" path without repeating, in the final report,
that no gate exists yet. An acknowledged trade is fine; an unmentioned one is the
worst of both.

### 7. Any failure at any step is an ERROR

Never continue past a failing step, and never report success over one. State
precisely which files were written and which were not, so the user can either
finish or revert with `git status` in hand.

**Do not commit.** Leave every file in the working tree for the user to review,
the same way `fx-upgrade` leaves its migrations.

## What duvet writes

**Every duvet command that writes runs only after none of these is a symlink:
`.duvet/config.toml`, each path it writes, and each parent directory of one
below the root.** duvet opens its output files without checking for links, so a
`.duvet/reports/report.json` or `.duvet/snapshot.txt` that is a symlink sends the
write wherever it points (verified on duvet 0.4.3: both were written through to
targets outside the repository). It reads `.duvet/config.toml` from the working
directory and follows a symlink there just as readily, and the config is what
names the report paths, so a linked config can point duvet's writes at paths no
check ever listed. Every command below that writes reads that config first.
Verified on 0.4.3, from `$repo_root`:

| Command | Writes |
|---|---|
| `duvet report` | `.duvet/snapshot.txt`, `.duvet/reports/report.json`, `.duvet/reports/report.html`, one TOML per spec section under `.duvet/requirements/` |
| `duvet report --ci` | the two reports and `.duvet/requirements/` — not the snapshot |
| `duvet query -c implementation` | `.duvet/requirements/` |
| `duvet help` | nothing |

The snapshot and report paths are the config's `[report.*] path` values.
**Read them only from a verified in-repo config:** from `$repo_root`, confirm
that neither `.duvet` nor `.duvet/config.toml` is a symlink (`[ -L .duvet ] ||
[ -L .duvet/config.toml ]` must be false) before reading it. Where either is a
link, regenerate nothing and report no command: name the link and leave it to
the user, because the paths a link's target lists say nothing about this
repository. The guarded command repeats that check first in its loop, so a
config swapped for a link after the read still stops it before duvet reads one.
The command below lists the config itself and duvet's defaults, which the config
step 3e seeds uses;
**where a config names any other path, add that path and each of its parent
directories below the root to the loop** — an unlisted output path is one the
command never checks, and duvet writes through it. This is the one list, and the
guarded command below is the one regeneration command: step 4, the config header
step 3e seeds, `spec-writer`'s report, and every regeneration anyone is told to
run use this text, with the list matched to the config that way and nothing else
changed.

**Before adding a configured path, refuse it if it is empty, absolute, has
any `..` segment, or does not match `^[A-Za-z0-9._/-]+$`.** Every write stays
inside the repository (`adoption.md` § Who gates on what), and the loop only
refuses links — it cannot keep `/tmp/x` or `../x` inside the root, so listing
such a path would guard nothing and duvet would write outside the repository
anyway. The character set is what lets an accepted path go into the loop as a
bare word, unquoted, under both bash and zsh: a space would split it, `*`, `?`
or `[` would glob it, and a leading `=` or `~` would expand it, so the loop
would check a different path from the one duvet writes. Refusing is the fix,
not quoting — no path duvet needs is outside that set. On a refused path, regenerate
nothing and report no command: name the offending `[report.<name>] path =
"<value>"` in `.duvet/config.toml`, say that duvet's output must stay inside
the repository, and leave the config edit to the user. Otherwise, the command
is:

```bash
(root=$(git rev-parse --show-toplevel) && [ -n "$root" ] && cd "$root" && for p in .duvet .duvet/config.toml .duvet/reports .duvet/reports/report.json .duvet/reports/report.html .duvet/snapshot.txt .duvet/requirements; do if [ -L "$p" ]; then echo "refusing: $p is a symlink" >&2; exit 1; fi; done && rm -rf .duvet/requirements && duvet report)
```

**Run it only with the duvet version CI pins** — step 2's version check, with
the version the workflow installs. A snapshot regenerated by another version can
fail `duvet report --ci` with no change in the specs, and the only symptom is a
red CI job on a PR that changed nothing duvet reads.

It needs no skill installed, and runs unchanged under bash and zsh: no glob, no
`=word`, no unquoted expansion. The whole command runs in a subshell, so a
refusal's `exit 1` stops it without closing an interactive shell, and the
caller's working directory is left unchanged. A failed root lookup stops it
too: outside a repository `git rev-parse` prints nothing, and zsh treats `cd ""`
as success, so without `[ -n "$root" ]` the command would remove and write
`.duvet/` under the working directory. Where `duvet` is not on `PATH`,
replace each `duvet` word with the form step 2 recorded — as text, never
through an unquoted variable, which zsh does not word-split.

`.duvet/requirements/` holds a TOML per spec section at paths derived from the
specs, so its descendants cannot be listed ahead of time. Checking the directory
and then removing it closes that gap: once `.duvet/requirements` is known to be a
real in-repo directory, `rm -rf` deletes it and every descendant, links included,
without following any of them, and duvet recreates the tree fresh. The removal is
also the stale-TOML fix the config header explains. A `refusing:` line stops the
command before anything is removed or written; report the path and stop, as for
any failed step.

`duvet report --ci` and `duvet query` write only paths the guarded command has
just checked or recreated, so they run directly after it, inside the same
parentheses as step 4 does — appended after the closing parenthesis they would
run from the caller's directory, not the root.

**Step 6's CI job runs them unguarded, and that is safe only because of where it
runs — not because the checkout is clean.** A checkout can hold a symlink at any
of these paths: one can be committed and tracked like any file. What makes the
write harmless there is the job's shape: a GitHub-hosted runner is a fresh VM
discarded when the job ends, the workflow's token is read-only (`permissions:
contents: read`) and not left in the checkout (`persist-credentials: false`),
and the job holds no secrets, so a write through a link reaches nothing that
outlives the job or touches the repository. A contributor's machine has none of
those properties, which is why every local run is guarded. **The exemption holds
only for that shape.** On a self-hosted runner, which can persist between jobs,
or in a job granted write permissions or secrets, run the guarded loop before
the duvet steps.

## The half-adoption hazard — say this out loud

`.duvet/` existing is what flips `spec-writer` into duvet mode. A repo
where `.duvet/` was created but CI was never wired therefore gets **stricter spec
authoring with nothing enforcing it** — the worst of both trades.

So:

- Create `.duvet/` only after step 2 has verified duvet runs.
- If any step after 3 fails, say plainly that `.duvet/` now exists, that
  spec-writer will treat the repo as duvet-mode from now on, and exactly what
  remains (`duvet report` bootstrap, gitignore entries, CI job).
- Offer removing `.duvet/` as the clean revert if the user does not want to
  finish.
- **The no-CI branch of step 6 reaches this state without any step failing.**
  That is the one path where half-adoption is a legitimate outcome rather than a
  bug, and it is exactly why that branch ends in an explicit keep-or-revert
  question instead of a bare informational note. Never take it silently.
- A missing `[[source]]` block is the same hazard on a delay: everything passes
  today and the gate is unfixable the day a spec lands. Step 3a is not optional
  for the same reason this section is not optional.

## Report

On success. **Every line is conditional on what actually happened** — report the
install method that was used, the source patterns that were confirmed, and the CI
line that matches the branch taken in step 6. Do not print a line for a file that
was not written:

```
Duvet adopted:
  <mise config path>  + cargo:duvet 0.4.3 (rust already pinned / rust pinned by <toolchain file>, no rust key / + rust <version>)
                        — or: cargo:duvet <version> already pinned, left as-is
                        — or, per floating existing pin: <tool> = "<value>" is NOT exact,
                          left as-is; CI installs <X.Y.Z> (chosen at adoption) — or, with
                          no CI workflow, nothing in the repo pins <tool> exactly
                        — or: mise path not taken — repo pins Rust <pin>, below duvet's minimum; left as-is
                        — or: cargo +<rust-ver> install duvet --version <v> --locked; pinned in-repo only by the CI workflow
                        — or: cargo +<rust-ver> install duvet --version <v> --locked; NO in-repo pin (no CI workflow) — install duvet <v> everywhere
  .duvet/config.toml  created (snapshot + JSON report, no specifications yet)
                        [[source]]: <the confirmed patterns, with comment styles>
  .duvet/snapshot.txt bootstrapped (empty — no specs registered yet)
  .gitignore          + .duvet/reports/, .duvet/requirements/
  <CI line — exactly one of:>
    .github/workflows/duvet.yml  created (duvet query -c implementation; duvet report --ci)
    <existing workflow path>     MODIFIED — duvet job added to an existing workflow
    NO CI GATE                   this repo uses other CI or none. .duvet/ exists, so
                                 spec-writer now requires annotations, but nothing
                                 verifies them until you add the two commands yourself

Nothing committed — review with git status.
Next: /spec-writer now writes specs in duvet mode, and reports the
[[specification]] stanza to add to .duvet/config.toml for each new spec.
Make the "Requirements traceability" job a required check for it to gate merges.
```

The CI line is the one most easily got wrong: printing `.github/workflows/duvet.yml
created` unconditionally is false on the modified-existing-workflow path and
actively misleading on the no-CI path, where it claims a gate that does not exist.

On decline: say nothing beyond continuing the calling skill's normal work.

## Open questions

Tracked here deliberately rather than improvised mid-adoption:

- **A durable opt-out for the offer.** A decline currently persists only for the
  run (see "The offer"), so the question recurs on every explicit run. A
  fix needs a persisted signal, and every candidate — a `.duvet-declined` marker,
  a key in `.coderabbit.yaml`, a new config file for this catalog — is either a file
  `fx-setup` may not invent or a schema shared with other skills.
  It needs designing across `fx-setup`, `fx-upgrade`, and
  `spec-writer` at once. Until then the honest description above stands.
