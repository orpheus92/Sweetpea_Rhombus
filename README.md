# Sweetpea_Rhombus

An implementation of SweetPea's experiment-design language in Rhombus.

## Overview

SweetPea is a domain-specific language for specifying counterbalanced
experimental designs. A design declares factors and their levels, states which
factors must be crossed, and adds constraints; SweetPea then produces trial
sequences that satisfy the specification.

This project reimplements that capability in Rhombus. A design is written as a
set of declarations in the host language, validated during compilation,
encoded as a Boolean satisfiability problem, solved by an external SAT solver,
and decoded back into trial sequences. No stage of the pipeline depends on the
Python implementation.

Validation occurs at expansion time and rejects several classes of
specification error before any code executes: references to undeclared
factors, levels that do not exist, derived predicates whose arity contradicts
their declaration, duplicate levels, and factors named in a crossing but
absent from the design. Errors are reported even when they occur in code paths
that are never evaluated.

Constraints are declared once. A single declaration determines both the
clauses given to the solver and the predicate used to verify a finished
sequence, so the two representations cannot diverge. This property is the
central design commitment of the implementation, and it is what makes
SweetPea's `Sequential` bug — encoder and checker disagreeing about the same
constraint — unrepresentable here.

**Status.** This is a research pilot intended to evaluate the approach, not a
tool for generating experiments used in studies.

## Documentation

The full documentation lives in [`scribblings/`](scribblings/), written in
Scribble — the documentation language Racket and Rhombus use themselves, so the
examples are checked against the real bindings rather than copied into prose.
It is split the way SweetPea Python's is:

- **Guide** — installation, the notation, crossings, derived factors, nesting,
  constraints, sampling strategies, and checking a sequence.
- **Reference** — every exported form and function in `sweetpea.rhm`,
  `constraints.rhm` and `synthesize.rhm`, plus the internals worth knowing.

To build it:

    scribble --htmls scribblings/sweetpea.scrbl
    open sweetpea/index.html

`scribble --pdf` and `--latex` work from the same source.

## Quick start

Racket 9.3 or later, `raco pkg install --auto rhombus`, and a SAT solver
(`brew install cryptominisat`). Full instructions, including the macOS
Homebrew checksum problem and why conda's Racket will not work, are in the
Installation section of the guide,
[`scribblings/sweetpea.scrbl`](scribblings/sweetpea.scrbl).

If you have no package manager to hand, or you want the `#'unigen` sampling
strategy, one script covers both binaries:

    sh tools/install-samplers.sh

It installs `unigen` and `cmsgen`, and installs a `cryptominisat5` from the
same archive **only if you do not already have one** --- so on a machine with nothing on it,
this and Racket are all you need, and on a machine with Homebrew's solver it
leaves that alone rather than shadowing it.

It installs into `~/.local` without `sudo` (set `PREFIX=/usr/local` to go
system-wide), keeps each binary beside the libraries it loads through
`@executable_path`, clears macOS quarantine, verifies the result runs, and
tells you if the bin directory is not on your `PATH`.

None of this is needed for `#'iterate`, `#'uniform` or `#'random` if you
already have a solver --- and `tests/unigen.rhm` and `tests/cmsgen.rhm` report
themselves skipped when their binary is absent, so the suite stays green
without them.

    git clone https://github.com/orpheus92/Sweetpea_Rhombus.git
    cd Sweetpea_Rhombus
    racket examples/pilot.rhm

Expect a table of three four-trial sequences:

    3 trial sequences found.

    Experiment 1:
        color  size
        -----  -----
    1   blue   large
    2   blue   small
    3   red    large
    4   red    small

## What a design looks like

    factor color: ["red", "blue"]
    factor word:  ["red", "blue"]

    factor congruency(color, word):
      [derived con(a, b): a == b,
       derived inc(a, b): a != b]

    experiment plan:
      ~design: [color, word, congruency]
      ~cross: [color, congruency]
      ~min_trials: 12
      ~constraints: [no_repeats(congruency), at_most_k_in_a_row(2, color)]

    print_experiments(plan, synthesize_trials(plan, 3))

## Running everything

    bash tests/run-tests.sh

Three groups, in one go: the test modules, the `bad-*.rhm` designs (which must
*fail* to compile), and a smoke run of every example. The inventory of both is
in the guide under *Running everything*.

## Layout

    tools/            install-samplers.sh, which fetches unigen
    sweetpea.rhm      the notation: factor, experiment, derived levels
    constraints.rhm   the requirement vocabulary and the constraints
    synthesize.rhm    geometry, encoding, solving, decoding, sampling, printing
    examples/         28 runnable designs
    tests/            29 test modules plus 8 must-fail designs
    scribblings/      the guide and reference, in Scribble

## License

See [LICENSE](LICENSE).
