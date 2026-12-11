#lang rhombus/scribble/manual

@title{Sweetpea_Rhombus}

An implementation of SweetPea's experiment-design language in Rhombus.

@local_table_of_contents()

@section{Overview}

SweetPea is a domain-specific language for specifying counterbalanced
experimental designs. A design declares factors and their levels, states which
factors must be crossed, and adds constraints; SweetPea then produces trial
sequences that satisfy the specification.

This project reimplements that capability in Rhombus. A design is written as a
set of declarations in the host language, validated during compilation, encoded
as a Boolean satisfiability problem, solved by an external SAT solver, and
decoded back into trial sequences. No stage of the pipeline depends on the
Python implementation.

Validation happens at expansion time, and rejects several classes of
specification error before any code executes: references to undeclared factors,
levels that do not exist, derived predicates whose arity contradicts their
declaration, duplicate levels, and factors named in a crossing but absent from
the design. Errors are reported even when they occur in code paths that are
never evaluated.

Constraints are declared once. A single declaration determines both the clauses
given to the solver and the predicate used to verify a finished sequence, so
the two representations cannot diverge. That is the central design commitment
of the implementation, and the section below on declaring a constraint once
takes it up in detail.

@bold{Status.} This is a research pilot intended to evaluate the approach, not
a tool for generating experiments used in studies; the last section lists what
is missing.

@section{Installing}

Three things: Racket, Rhombus, and a SAT solver.

Racket 9.3 or later. Note that conda will not do --- conda-forge's Racket is
years out of date.

@verbatim{
  brew install --cask racket
  raco pkg install --auto rhombus
  brew install cryptominisat
}

On Linux, install Racket from the official installer script and use
@tt{apt install cryptominisat} for the solver.

The Homebrew cask occasionally fails with a checksum mismatch, because Racket
sometimes re-publishes an installer without bumping the version. Installing
from @tt{https://download.racket-lang.org/} works in that case.

The solver is needed for @rhombus(#'iterate), which is the default, and for
@rhombus(#'uniform); @rhombus(#'random) runs without one. Any solver that reads
DIMACS CNF and answers @tt{s SATISFIABLE} will do --- @tt{minisat} and
@tt{picosat} both work --- and is named with the @rhombus(~solver) argument.
SweetPea shells out to the same CryptoMiniSAT executable, so if SweetPea
already runs, a solver is already installed.

@subsection{The sampling binaries}

@rhombus(#'unigen) and @rhombus(#'cmsgen) need the @tt{unigen} and
@tt{cmsgen} executables. SweetPea publishes builds of both for macOS and
Linux, and this repository has a script that fetches the right ones. The same
script installs a @tt{cryptominisat5} from the same archive if you do not
already have one, so on a machine with nothing installed this and Racket are
the whole setup:

@verbatim{
  sh tools/install-samplers.sh
}

It installs into @tt{~/.local} by default --- no @tt{sudo} --- and prints what
it wrote and whether @tt{~/.local/bin} is on your @tt{PATH}. Set
@tt{PREFIX=/usr/local} to install system-wide instead.

Two things the script handles that a manual install gets wrong. Each binary
loads its libraries through @tt{@"@"executable_path}, so it only runs with its
@tt{.dylib} siblings beside it --- moving @tt{unigen} alone onto your @tt{PATH}
fails with @italic{Library not loaded}. The script therefore keeps the whole
folder together and puts a one-line wrapper on the @tt{PATH} instead of a
symlink, because @tt{@"@"executable_path} resolves next to the real binary. And
on macOS everything downloaded is quarantined, which it clears for the folder
in one go rather than one refusal at a time.

If you already have a @tt{cryptominisat5}, the script leaves it alone rather
than shadowing it; if you have none, it installs the one from the same archive.

None of this is needed unless you want @rhombus(#'unigen) or
@rhombus(#'cmsgen). @tt{tests/unigen.rhm} and @tt{tests/cmsgen.rhm} report
themselves skipped when their executable is absent, and the suite stays
green.

To install this library itself, from a checkout:

@verbatim{
  raco pkg install --auto
}

@subsection{Building this documentation}

This document is written in Rhombus Scribble, so building it needs one more
package:

@verbatim{
  raco pkg install --auto rhombus-scribble-lib
  scribble --htmls scribblings/sweetpea.scrbl
}

That writes a @tt{sweetpea} directory beside the sources; open
@tt{sweetpea/index.html}. Use @tt{scribble --pdf} instead for a PDF, which
additionally needs @tt{pdflatex}.

To have the documentation built and installed along with the package, so that
@tt{raco docs} finds it, add these to @tt{info.rkt}:

@verbatim{
  (define scribblings '(("scribblings/sweetpea.scrbl" (multi-page))))
  (define build-deps '("rhombus-scribble-lib" "scribble-lib" "racket-doc"))
}

and run @tt{raco setup -l sweetpea-rhombus}.

@section{Quick start}

@verbatim{
  racket examples/pilot.rhm
}

@verbatim{
  3 trial sequences found.

  Experiment 1:
      color  size
      -----  -----
  1   blue   large
  2   blue   small
  3   red    large
  4   red    small
}

If that runs, everything is installed.

@section{What a design looks like}

@rhombusblock(
  factor color: ["red", "blue", "green"]
  factor word:  ["red", "blue", "green"]

  // a derived factor: its level follows from its parents' levels
  factor congruency(color, word):
    [derived con(a, b): a == b,
     derived inc(a, b): a != b]

  experiment plan:
    ~design: [color, word, congruency]    // everything a trial carries
    ~cross: [color, congruency]           // what must be balanced
    ~min_trials: 12
    ~constraints: [no_repeats(congruency), at_most_k_in_a_row(2, color)]

  print_experiments(plan, synthesize_trials(plan, 3))
)

Because factors and levels are bindings rather than strings, a constraint names
a level instead of quoting one:

@rhombusblock(
  exclude(color, color.red)      // checked when the module is compiled
  exclude(color, color.pink)     // pink: identifier not provided by color
  exclude(color, "pink")         // compiles; fails when the constraint runs
)

The last line is SweetPea's situation: @tt{Exclude((color, "pink"))} is a
well-formed call that builds a perfectly good constraint about a level no trial
can have. The @tt{tests/bad-level.rhm} design puts that typo inside a function
that is never called, and it does not compile.

@section{Crossings}

@rhombus(~design) is everything a trial carries; @rhombus(~cross) is what must
be balanced. They are separate, and the design may be the wider of the two: a
factor in the design but not the crossing varies freely.

The crossing decides how long a design is --- one trial per combination of the
crossed factors' levels, so two colours against two sizes is four trials. A
combination's share is stated as a count between two bounds, which is what lets
weights, @rhombus(~min_trials) and coverage all fall out of the same
requirement rather than needing machinery of their own.

@italic{A crossing says nothing about order.} It says how often each
combination appears, and a solver is free to block them together --- left to
itself it does. The @tt{examples/stroop.rhm} design shows this: the crossing
alone, solved with @rhombus(#'iterate), puts the same colour in adjacent trials
nine times and repeats a whole trial three times. That satisfies the design. It
is not a sequence anyone would run. So a real design either says what it wants
of the order, with constraints, or draws uniformly from the valid sequences
instead of taking the first, which is what @rhombus(#'random) does.

@subsection{Weights}

@rhombusblock(
  factor color: ["red" ~weight 2, "blue"]
)

A level of weight @italic{w} is combined @italic{w} times with each combination
of the other crossed factors' levels, so the crossing takes the product of the
weight sums in trials --- @tt{(2+1) x (1+1) = 6} above --- while the set of
distinct combinations is still the product of the level counts, and each
combination is entitled to the product of its own levels' weights. Because the
crossing already stated its requirement as a count between two bounds, weights
cost the encoding nothing. A derived level can be weighted the same way.

Where this stops short of SweetPea: a weight on an @italic{uncrossed} factor
leaves the geometry alone. There a weight also biases sampling; here it does
not.

@subsection{Lengthening a design}

@rhombus(~min_trials) is SweetPea's @tt{MinimumTrials}. A segment always holds
at least one full crossing, and the keyword can only ask for more. The trials
beyond one crossing spread over the combinations --- each appears the floor or
the ceiling of the average, never more. Under @rhombus(~within) it lengthens
each segment, as SweetPea does when a @tt{MinimumTrials} is pushed into a
nested block.

@rhombus(~cover) is SweetPea's @tt{CoverAllCombinations}: every realizable
combination of the listed factors must appear in some trial. A factor outside
the crossing is otherwise free, so nothing guarantees a particular combination
ever shows up. Coverage can lengthen the design too --- one trial per
combination at least, rounded up so the crossing still gets whole passes.

A combination that cannot occur is not required. The case SweetPea's
documentation names is one contradicting a derived level's predicate, and that
is decided by calling the predicate, which is why that requirement lives beside
@rhombus(derivation) rather than with the other constraints. A combination
ruled out for any other reason is still required, and the design then has no
solution. The listed factors must be unweighted, as in SweetPea. Not
implemented: @tt{optional}, the factors SweetPea gives up one at a time when
the design has no solution.

Both are keywords rather than constraints because both change how many trials
exist, which is geometry and not a condition on an assignment --- and because
that is what they are in SweetPea, where @tt{MinimumTrials.apply} only sets a
field on the block and its checker returns true unconditionally.
@rhombus(cover_all_combinations) is available as a plain constraint when the
design is already long enough.

@subsection{Several crossings at once}

A design often has to balance more than one thing. @rhombus(~cross) takes a
list of lists for that, which is SweetPea's @tt{MultiCrossBlock}:

@rhombusblock(
  experiment plan:
    ~design: [color, size, task]
    ~cross: [[color, size], [color, task]]
)

Each crossing is balanced on its own, over its own combinations. The block is
as long as the largest of them needs, and a crossing smaller than that spreads
its combinations over the same trials --- which the floor/ceiling bounds above
already said for @rhombus(~min_trials), so this needed no new machinery.

Two restrictions, both SweetPea's:

@itemlist(
  @item{Crossings of @italic{different sizes} are refused unless you ask for
        them with @rhombus(~mode: #'weight), which is its
        @tt{RepeatMode.WEIGHT}. The default, @rhombus(#'equal), matches
        @tt{RepeatMode.EQUAL}: it would rather refuse than pick a way to
        reconcile them.}
  @item{Crossings must share a @italic{preamble}, unless you say which way to
        reconcile them. A window factor in one crossing and not another gives
        them different ones, and they would then be balanced over different
        stretches of trials. @rhombus(~alignment: #'equal), the default,
        refuses --- as SweetPea's @tt{AlignmentMode.EQUAL_PREAMBLE} does.
        @rhombus(#'post_preamble) starts every crossing after the longest
        preamble; @rhombus(#'parallel_start) lets each begin at its own, which
        can make the block shorter.}
)

@rhombus(#'iterate) and @rhombus(check_sequence) handle any number of
crossings. @rhombus(#'random) lays out the first and reaches the rest by
rejection, which is correct for every configuration and costs only speed.

@subsection{Running the crossing again}

A design with more trials than one crossing needs has to put the extra trials
somewhere, and there are two defensible answers.
@rhombus(~mode: #'weight) balances over the whole block: each combination gets
its share of the trials, wherever they fall. @rhombus(~mode: #'repeat) cuts
the block into repetitions of one crossing and balances each on its own, so
the design is the crossing, run again.

@rhombusblock(
  experiment plan:
    ~design: [color, size]
    ~cross: [color, size]
    ~min_trials: 8
    ~mode: #'repeat
)

Over a whole number of repetitions both modes give every combination the same
count --- two of each, here. They differ in where the combinations may sit.
This sequence has two of each and is accepted by @rhombus(#'weight), but no
half of it is a crossing, so @rhombus(#'repeat) rejects it:

@verbatim{
  red/small red/small red/large red/large | blue/small blue/small ...
}

The repetitions need not divide the trial count. Seven trials over a crossing
of four is one whole repetition and then a partial one of three, which holds
three distinct combinations without holding all four --- the same floor and
ceiling bounds as everywhere else, applied to a shorter stretch. Those counts
were checked against SweetPea directly and against a brute-force enumeration
of all @tt{4^n} assignments; @tt{tests/repeat.rhm} keeps both.

A repetition belongs to a @italic{crossing}, not to the block. Crossing four
combinations against two, the first comes round every four trials and the
second every two:

@rhombusblock(
  experiment plan:
    ~design: [color, size, task]
    ~cross: [[color, size], [task]]
    ~mode: #'repeat
)

Four trials, @rhombus(color) against @rhombus(size) covering all four
combinations, and @rhombus(task) alternating pair by pair. There are 96 such
sequences; balancing @rhombus(task) over the whole block instead gives 144, so
this is not a distinction without a difference. Both numbers were brute-forced
over all @tt{8^4} assignments and are asserted in @tt{tests/merge.rhm}.

SweetPea says the same thing in other words: it balances a crossing over
stretches of @tt{crossing_size * crossing_weight} trials, and @tt{REPEAT} is
what leaves the weight at 1 rather than growing it to span the block. That one
sentence covers all three modes.

@rhombus(#'repeat) also composes with @rhombus(~within): the segment says
where a stretch of trials ends, the repetitions say how often each crossing
comes round inside it, and a segment holds a whole number of them. That
combination is how SweetPea's @tt{Merge} of a nested block with a plain one is
written here.

Neither @tt{Repeat} nor @tt{Merge} needs a block type of its own. Both
re-create a block with the mode changed, constraints added and crossings
concatenated, and all three of those are clauses. Run against SweetPea, a
@tt{Merge} of two plain blocks is indistinguishable from a
@tt{MultiCrossBlock} over both crossings with @tt{mode=REPEAT} --- the same
geometry and the same sequences.

@subsection{Counting trials}

@rhombus(geometry_of) answers every question about the shape of a design before
any solving happens: @rhombus(n_trials) is how long it is, @rhombus(seg_len)
how long one segment is, @rhombus(combos) the crossed combinations that
survive, and @rhombus(preamble) and @rhombus(stride) say, per factor, where its
levels begin and how often they recur.

@section{Derived factors}

A derived factor's level in a trial is a function of its parents' levels, so it
is never a free choice. Four shapes beyond a plain within-trial predicate:

@itemlist(
  @item{@rhombus(~width) @italic{w} reads @italic{w} consecutive trials of each
        parent --- width 1 is SweetPea's @tt{WithinTrial}, 2 its
        @tt{Transition}, any @italic{w} its @tt{Window}. The factor then has no
        level for the first @italic{w}-1 trials of a segment, which is
        SweetPea's preamble.}
  @item{@rhombus(~stride) and @rhombus(~start) give a factor a level every
        @italic{s} trials rather than every trial, and say where its levels
        begin.}
  @item{@tt{else} is SweetPea's @tt{ElseLevel}: a level with no predicate of
        its own, holding exactly when none of the others does.}
  @item{A derived factor may derive from another, which composes without
        anything further in the encoder.}
)

A derived factor can be crossed, because its level variables are ordinary
variables and the crossing never learns where they came from. Crossing one
together with its parents asks for something contradictory, and
@rhombus(~require_complete_crossing) decides what happens then --- no solution,
which is SweetPea's default, or a crossing over the combinations that can
actually occur.

@section{Continuous factors}

Not everything in a trial is chosen from a set. A jittered interval, a reward,
a deadline --- these are drawn from a distribution, and no solver is involved:

@rhombusblock(
  def isi = continuous("isi", uniform(0.8, 1.2))
  def jitter = continuous("jitter", gaussian(0.0, 0.05))

  experiment plan:
    ~design: [color, task]
    ~cross: [color, task]
    ~continuous: [isi, jitter]
)

Five distributions: @rhombus(uniform), @rhombus(gaussian),
@rhombus(exponential), @rhombus(log_normal), and @rhombus(custom), which takes
a list of factors and a function over the values they hold in that trial:

@rhombusblock(
  def reward = continuous("reward",
                          custom([task, isi],
                                 fun (t, i): if t == "go" | 10.0 * i | 0.0))
)

A continuous factor may also read @italic{earlier} trials, which is
SweetPea's @tt{ContinuousFactorWindow}:

@rhombusblock(
  def rt = continuous("rt", uniform(0.2, 1.0))
  def slowing = continuous("slowing",
                           custom([window(rt, 2)],
                                  fun (w): w[1] - w[0]))
)

@rhombus(window(rt, 2)) hands the sampler the last two values of
@rhombus(rt), oldest first --- the order @rhombus(~width) already uses on a
derived factor. It takes @rhombus(~stride) and @rhombus(~start) as well. A
trial the window cannot reach, because it is too early or off the stride,
leaves the factor with no value there at all, the same way a derived window
factor has none inside its preamble.

These are SweetPea's @tt{ContinuousFactor}, its @tt{ContinuousFactorWindow}
and its five @tt{Distribution} classes. SweetPea keeps them out of the solver entirely --- they are drawn
after the discrete sequence exists --- and so does this. They are never
crossed, never constrained, and never given a variable.

That is why they go in their own clause rather than in @rhombus(~design).
SweetPea puts a @tt{ContinuousFactor} in the design and then filters it out
again at every stage; here the separation is in the notation, so nothing
downstream has to remember to exclude them. A trial is its design values
followed by its continuous ones, and @rhombus(column_names) gives the order.

They travel with the sequence: @rhombus(print_trials) shows them to three
decimals, and @rhombus(save_experiments_csv) writes them.

@section{Nesting}

@rhombus(~within) holds a factor constant across each instance of the inner
design, which is SweetPea's @tt{Nest}:

@rhombusblock(
  experiment plan:
    ~design: [color, size]
    ~cross: [color, size]
    ~within: session
)

The inner design is repeated once per level of @rhombus(session), and each
repetition is balanced on its own. Those repetitions are called
@deftech{segments} here, and @rhombus(seg_len) is how long one is.

@rhombus(~within) takes one factor or a list of them. SweetPea's @tt{Nest}
takes an outer @italic{block} rather than a factor, so the outer may cross
several factors; with a list, a segment holds one combination of them constant,
and the combinations --- not the individual levels --- are what gets crossed
over the segments. Two sessions crossed with two groups gives four segments.
An outer factor may not also appear in @rhombus(~design); that does not
compile.

@rhombus(~in_order) then takes the combinations in the order the factors were
declared, which is SweetPea's @tt{Sequential}. Ordering the segments is a
property of the design, so it is stated in the design rather than written as a
constraint --- which is also the decision that makes the bug described in
@secref("declared_once") unrepresentable here.

@subsection{Scoping a constraint to a segment}

@rhombus(within_each) is the scope SweetPea gives by attaching a constraint
list to the inner block of a @tt{Nest}:

@rhombusblock(
  no_repeats(size)                // no two adjacent trials, anywhere
  within_each(no_repeats(size))   // ... except across a session boundary
)

It is a combinator rather than a kind of constraint. The wrapped constraint is
asked for its requirements against a geometry one segment long, and the trial
indices that come back are shifted into each segment in turn. So it needs
nothing from the constraint and works for every one of them ---
@rhombus(within_each(pin(0, color, color.red))) opens every session on red ---
including constraints not written yet. Without a @rhombus(~within) factor there
is one segment and it changes nothing.

Under @rhombus(~within), @rhombus(print_trials) puts a blank line between the
segments, so a nested design reads as sessions rather than as one long block.

@section{Constraints}

Constraints name factors and levels directly --- @rhombus(no_repeats(color)),
@rhombus(exclude(size, size.small)) --- so a design never mentions an index.

Three are part of what a design @italic{means} and are never written by hand:
@rhombus(consistent) gives one level per factor per trial, @rhombus(crossed)
gives each combination its share of a segment, and @rhombus(derivation) ties a
derived factor to its parents. Four more are applied when the design calls for
them: @rhombus(sustained) and @rhombus(outer_crossed) for @rhombus(~within),
@rhombus(sequential) for @rhombus(~in_order), and
@rhombus(cover_all_combinations) for @rhombus(~cover).

The rest are written by hand:

@itemlist(
  @item{@rhombus(exclude(f, level)) --- a level that never appears.}
  @item{@rhombus(pin(i, f, level)) --- a level fixed to a trial. A negative
        index counts back from the end, and an index outside the sequence gives
        a design with no solution rather than an error, both as SweetPea
        documents.}
  @item{@rhombus(no_repeats(f)) --- no two adjacent trials share a level.}
  @item{@rhombus(at_most_k_in_a_row(k, t)), @rhombus(at_least_k_in_a_row(k, t))
        and @rhombus(exactly_k_in_a_row(k, t)) --- SweetPea's
        @tt{AtMostKInARow} and friends, for any @italic{k}.}
  @item{@rhombus(exactly_k_multiple_in_a_row(k, t)) --- runs whose length is a
        multiple of @italic{k}.}
  @item{@rhombus(exactly_k(k, f, level)) --- exactly @italic{k} trials carry
        this level.}
  @item{@rhombus(latin_square([f, g])) --- Latin square counterbalancing over
        any number of factors.}
  @item{@rhombus(within_each(c)) --- any constraint, inside each segment only.}
)

@subsection{Run-length targets}

The run-length constraints take a target that is either a factor, in which case
the rule applies to each of its levels separately, or a single
@rhombus([factor, level]) pair:

@rhombusblock(
  at_most_k_in_a_row(1, color)            // no colour twice running
  at_least_k_in_a_row(2, [color, "red"])  // red, when it appears, appears twice
)

SweetPea's @tt{AtMostKInARow} accepts the same two shapes. A @rhombus(Factor)
is not a @rhombus(List), so one @rhombus(match) separates them.

@subsection{Latin squares}

@rhombus(latin_square([item, order])) reads the sequence as rows of @italic{N}
trials. Every row holds every level of both factors, the second factor follows
the first by an offset that is constant within a row, and consecutive rows take
consecutive offsets, with the starting offset left to the solver. A row is what
SweetPea's guide calls a @italic{participant}: it sees one diagonal of the
crossing, so it sees every level of every factor without seeing every
combination, and the combinations are covered across participants.

Which way the cycle turns is not in SweetPea's documentation, and the two
directions admit different sequences, so it was settled against SweetPea
itself. Squares were passed to its @tt{sample_mismatch_experiment} with
@tt{LatinSquare([a, b])} in play, and at @italic{N} = 3 and @italic{N} = 4,
from either start, it accepts offsets that step @italic{down} by one per row
and rejects offsets that step up. The encoding here steps down. Agreement was
then checked both ways: five squares from this encoder were accepted by
SweetPea, and four sequences SweetPea generated are accepted here. Those four
are recorded in @tt{tests/latin_square.rhm}, so the agreement is retested on
every run without SweetPea installed.

The two factors need not have the same number of levels. The row is as long as
the longer factor --- SweetPea calls that the diagonal length --- and the
shorter one fills the row by repeating, so with four levels against two each
takes half of every row and the diagonal is read modulo two. The shorter count
must divide the longer, or no row can hold each of its levels equally often,
and @rhombus(latin_square) says so. Parity was checked the same way: four
4-against-2 squares from this encoder were accepted by SweetPea, and three of
its own are accepted here and kept as fixtures.

@subsubsection{More than two factors}

SweetPea generalizes beyond two factors by giving every factor except the
@deftech{main} one its own rotation, and stepping the vector of rotations like
an odometer with the last non-main factor least significant --- so the cycle is
as long as the product of the other factors' level counts. The main factor is
the @italic{last} factor with the most levels. Within a row its levels are a
permutation, and a trial whose main level sits at position @tt{p} takes level
@tt{(p + rot[k]) mod n[k]} of every other factor @tt{k}.

With two factors the odometer has a single digit, so consecutive rows differ by
one wherever the cycle begins, and where it begins can stay implicit. With
three or more the digits carry: which row may follow which depends on where the
cycle started. So the start has to become something the solver picks and the
checker searches over, and that is what @rhombus(Choice) is for --- a family of
auxiliary one-hot variables added to the requirement vocabulary for exactly
this purpose. The encoder allocates one variable per possible start and
requires that exactly one hold; the checker tries each start in turn. Both read
the family out of the requirements themselves, with @rhombus(choice_families),
so neither can disagree with the other about how many starts there are. This
constraint could not be written at all before @rhombus(Choice) existed, which
is why it refused three factors for as long as it did.

The rule is not documented in SweetPea either, so it was taken from its source
and then confirmed by running it. For three two-level factors it reports a
diagonal length of 2, a main index of 2, and the rotation cycle
@tt{[[0,0,0], [0,1,0], [1,0,0], [1,1,0]]}; the cycle computed here reproduces
that exactly, as it does @tt{[[0,0], [1,0], [2,0]]} for two three-level factors
and @tt{[[0,0], [0,1]]} for four levels against two. Three sequences SweetPea
generated for the three-factor design are kept as fixtures in
@tt{tests/latin_square.rhm}, alongside the two-factor and 4-against-2 ones, so
every case is retested on each run without SweetPea installed.

@subsection{Arguments that are checked}

Both consumers reach a constraint's requirements through one function,
@rhombus(reqs_of), which validates every atom against the geometry first.

Declaring a constraint once stops the encoder and the checker from disagreeing
about what a constraint @italic{means}. It does not stop an atom from naming a
trial, factor or level the design does not have, and until @rhombus(reqs_of)
checked, the two behaved differently when one did: @rhombus(pin(99, color, "red"))
on a four-trial design had the solver allocate a variable for a trial that does
not exist and return every sequence, while the checker crashed indexing the
sequence. @tt{tests/bad_constraints.rhm} holds that line, and separates it from
the case that is merely unsatisfiable --- @rhombus(exactly_k(99, ...)) asks for
more than the design can give, which SweetPea reports as no sequences rather
than an error, and so does this.

@subsection{Not implemented}

@itemlist(
  @item{@tt{CoverAllCombinations}' @tt{optional} factors, which SweetPea gives
        up one at a time when there is no solution.}
  @item{@tt{Relax}, which weakens a constraint when a design has no solution
        --- a search over @italic{k} rather than a declaration.}
  @item{@tt{ContinuousConstraint}: continuous factors are not in the encoding
        at all, and SweetPea keeps them out of its solver too.}
  @item{@tt{LatinSquare} over three or more factors.}
  @item{@tt{MultiCrossBlock}: more than one crossing over the same design.}
)

SweetPea's @tt{Relax}, its Latin-square release and coverage's @tt{optional}
form one concession ladder in its @tt{main.py} --- weaken, then release the
square, then drop optional factors --- cumulative and never taken back. None of
it is here.

@subsection{How they are tested}

@tt{tests/all_constraints.rhm} puts every constraint above through the same
three-way check, on a flat design, a nested one and a nested one in order: the
sequences the solver returns under the constraint, the sequences the checker
accepts, and a count worked out @italic{by hand} must all agree. The hand count
is what distinguishes this from a self-consistency test --- a requirement that
is wrong in the same way for both consumers would otherwise pass.

That is not hypothetical. On its first run the hand count disagreed with both
other columns for @rhombus(no_repeats(color)) together with
@rhombus(no_repeats(size)), and the hand count was the thing that was wrong:
both factors alternating gives the pair period 2, so a whole combination
repeats, and the answer is 0 rather than 4.

@section(~tag: "declared_once"){Declared once, used twice}

A constraint says which @italic{requirements} hold for a design. Every
requirement has one shape: of these atoms, between @rhombus(lo) and
@rhombus(hi) are true.

@rhombusblock(
  constraint pin(i, fi, li) ~given geom:
    [at_least(1, [Lev(i, fi, li)])]
)

From that one declaration, two things are derived by shared code:
@rhombus(cnf_of) produces clauses for the solver, and @rhombus(holds_in)
checks a finished sequence. A constraint author writes neither, so there is no
second copy to keep in step.

That matters because elsewhere the two do drift. SweetPea writes every
constraint twice --- 13 constraint classes carrying both an @tt{apply} and a
@tt{potential_sample_conforms}, around 250 lines of encoder against around 120
of checker --- with nothing tying them together. In
@tt{sweetpea/_internal/constraint.py} on upstream master, class @tt{Sequential}
computes the same quantity in two places and gets two answers:

@verbatim{
  apply()                      line 1466:  (i - preamble_size) // sustain_count
  potential_sample_conforms()  line 1487:  (i - preamble_size)
}

With three levels and two trials per segment, its @tt{RandomGen} returns
@tt{s1, s3, s2} and reports success. The @tt{tests/sequential_regime.rhm}
design runs exactly that case here: both strategies return a correct ordering,
and the checker rejects the sequence SweetPea accepts.

@section{Sampling strategies}

@rhombus(#'iterate) solves the CNF, adds a clause forbidding that answer, and
solves again. Distinct sequences, not uniformly sampled --- whichever the
solver prefers, and the same ones on every run. SweetPea's @tt{IterateSATGen}.

@rhombus(#'random) proposes a random ordering and keeps it only if the checker
accepts, which is rejection sampling --- SweetPea's @tt{RandomGen}. It needs no
solver and respects whatever constraints are in play. What it proposes are the
@italic{basic} factors; a derived factor's value is computed from its parents
and left empty inside its preamble, as SweetPea also does. Where the crossing
fixes a within-trial derived level, the free parents are drawn uniformly from
among the assignments that produce it, which is what keeps the result uniform
rather than merely valid.

@rhombus(#'uniform) is SweetPea's @tt{UniformGen}: it enumerates every
sequence the design admits and then draws from them, with replacement. It is
the only strategy that is uniform by @italic{construction} rather than by
argument, which makes it the oracle the other two are checked against --- at
the cost of enumerating first. @rhombus(~uniform_cap) bounds that, and it
refuses rather than grinding when a design exceeds it.

Measured on a 2x2 design, 2400 draws over the 24 possible sequences: every draw
valid, all 24 seen, chi-square 18.56 on 23 degrees of freedom against a p=.001
critical value of 49.73. The test asserts at p=.001 rather than p=.05
deliberately, since a chi-square test at p=.05 rejects a correct sampler about
one run in twenty.

@section{Getting the trials out}

@rhombusblock(
  print_experiments(plan, synthesize_trials(plan, 3))
  save_experiments_csv(plan, synthesize_trials(plan, 3))
)

@rhombus(print_experiments) is for reading; @rhombus(save_experiments_csv) is
for keeping. The second writes @tt{experiment_0.csv}, @tt{experiment_1.csv} and
so on --- one file per sequence, a header row of factor names, one row per
trial --- and returns the paths it wrote. Pass @rhombus(~prefix) to put them
somewhere else.

Quoting follows RFC 4180, so a level name containing a comma survives the round
trip. A factor with no level on a trial, such as a window factor inside its
preamble, writes an empty field.

@rhombus(experiments_to_dicts) gives the same data keyed by factor name, for
feeding something other than a file, and @rhombus(tabulate_experiments) prints
how often each combination of the factors you name occurs, with its share ---
SweetPea's @tt{tabulate_experiments}. @rhombus(tabulation) returns the same
counts as data.

@section{When there is no solution}

A design can ask for more than any sequence can give. Relaxing it produces
another @italic{design} --- the same experiment with fewer constraints:

@rhombusblock(
  let r = relax(plan, ~drop: [no_repeats(color), no_repeats(size)])
  r.dropped                  // ["no_repeats(color)"]
  synthesize_trials(r.plan, 5)
)

@rhombus(~drop) lists what you are willing to lose, in the order you would
lose it. The design is tried whole, then without the first, then without the
first two, and so on, and the first rung with a solution is what comes back.
The design you wrote is not altered: relaxing builds another one.

That matters more than it may look. @rhombus(r.plan) is an experiment like any
other, so the encoder and the checker still come from one declaration, and
@rhombus(check_sequence) judges a sequence against what the relaxed design
actually says. SweetPea instead steps one constraint's @tt{k} inside the
solver loop and tells you afterwards what it settled on --- so the design that
ran is not the design that was written, and nothing you hold is that design.

The order is yours rather than ours because there is no general answer to which
constraint should go first. Searching for the smallest set to drop would be
exponential, and would decide something only the person running the experiment
can.

@section{Checking a sequence}

A sequence need not have come from here to be judged here.
@rhombus(check_sequence) names the constraints a sequence breaks, and
@rhombus(mismatches) also says where:

@rhombusblock(
  check_sequence(plan, seq)   // ["derivation(congruency)"]
  for (m in mismatches(plan, seq)):
    println(m.name ++ " at " ++ to_string(m.trials))
)

Pass @rhombus(~constraints) to judge a sequence against a rule the design does
not carry, which is how to ask whether a sequence @italic{would} have been
acceptable under it.

A constraint is named by the call that made it --- @tt{no_repeats(color)},
@tt{pin(1, color, "blue")}, @tt{within_each(no_repeats(color))} --- so a report
names what was written rather than a class, and two uses of one constraint are
told apart. Nothing has to be declared to get this: the @rhombus(constraint)
form builds the name from its arguments, for a constraint written outside this
library as much as one inside it.

Nothing in a constraint has to be taught how to explain itself. A constraint is
a list of requirements, a requirement is atoms with bounds, and an atom carries
a trial number --- so the trials worth looking at are the ones a failing
requirement names, for a hand-written rule and for a derived factor alike. The
crossing and every derivation are constraints too, which is why
@rhombus(check_sequence) judges them in the same breath: SweetPea's
@tt{sample_mismatch_experiment} returns factors, constraints and crossings as
three separate keys, and the single declaration is what collapses them into
one.

A sequence of the wrong length is a different kind of thing --- the wrong
input, not an unsatisfied constraint --- and is an error rather than a report,
on the same line @rhombus(reqs_of) draws for an atom naming a trial the design
does not have. That case used to pass silently when the sequence was too
@italic{long}, because no requirement mentions a trial past the last one.

@section{Running everything}

@verbatim{
  bash tests/run-tests.sh
}

Three groups in one go: 29 test modules, 8 designs that must @italic{fail} to
compile, and a smoke run of all 28 examples. @tt{tests/unigen.rhm} and
@tt{tests/cmsgen.rhm} check nothing and report themselves skipped unless their
executable is on @tt{PATH}, so the suite stays green without them. The examples are built with
@tt{raco make} first; without that they run from whatever
@tt{examples/compiled/} holds, which after a library change is the previous
version, and the suite then passes against code that is no longer there.

Each design that must fail names the message it is about on a
@tt{// EXPECT: } line, and has to be rejected for @italic{that} reason.
Failing to compile is not enough on its own: a library that does not compile
makes all eight fail, and without the expected message they would all report
success while testing nothing. That is not hypothetical either --- a parse
error in @tt{synthesize.rhm} once had @tt{bad-level.rhm} "pass" with a
complaint about @tt{synthesize.rhm}.

Every test that matters compares against a hand count or a brute-force
enumeration rather than against the other consumer, because a requirement that
is wrong in the same way for both would otherwise pass. That is not
hypothetical: on its first run the hand count disagreed with both other columns
for a pair of @rhombus(no_repeats) constraints, and the hand count was the
thing that was wrong.

@section{Limitations}

The notation's checks happen at compile time; the encoding does not ---
everything from @rhombus(geometry_of) onward runs at run time.

Not implemented:

@itemlist(
  @item{The @tt{optional} factors of @tt{CoverAllCombinations}, and
        @tt{Relax}, which searches over @italic{k} rather than declaring
        anything. Both belong to SweetPea's concession ladder, which sits
        awkwardly with declaring a constraint once.}
  @item{@tt{tabulate_experiments}' neural-network cousins,
        @tt{auto_correlation_scores_sample_within} and
        @tt{_samples_between}. Those train a model to predict a factor from
        preceding trials; they belong in a statistics environment rather than
        in the design language.}
  @item{@tt{LatinSquare} over three or more factors, which needs an odometer
        over the rotations of all but the longest.}
  @item{@tt{CMSGen} and @tt{UniGen} as strategies. Both are largely a matter
        of invoking a different solver executable, but neither binary was
        available to test against, and a sampler that has never been run is
        worse than one that is absent.}
  @item{@tt{Repeat} and @tt{Merge}, and with them @tt{RepeatMode.REPEAT} and
        the per-crossing sustain counts they carry.}
)

Two of nine sampling strategies are offered: @rhombus(#'iterate), which is
@tt{IterateSATGen}, and @rhombus(#'random), which is @tt{RandomGen}. Of the
rest, @tt{UniformGen}, @tt{CMSGen} and @tt{UniGen} would be worth having ---
CMSGen and UniGen are largely a matter of invoking a different solver
executable, but neither binary was available to test against. @tt{SMGen} and
@tt{GuidedGen} are measurably non-uniform and @tt{IterateILPGen} is parked
upstream, so none of those three is a target.

@include_section("reference.scrbl")
