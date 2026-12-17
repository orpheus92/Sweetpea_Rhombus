#lang rhombus/scribble/manual
@// A documented binding must be imported into the document itself at label
@// phase, or `doc` reports "identifier to document has no for-label binding".
@// `docmodule` only declares which module a binding is documented as coming
@// from; it does not bring the name into scope.
@//
@// `rhombus open` has to be here too, not just this library's modules: the doc
@// entry forms resolve a binding's space (such as `rhombus/defn`) through
@// label-phase bindings, so without it even a correctly imported `factor` is
@// reported as having no for-label binding. Every library in the Rhombus
@// distribution that documents a macro opens `rhombus` this way.
@//
@// None of this library's exported names collides with one of `rhombus`'s
@// own, so all three modules can be opened here. (`at_most` and `at_least` are
@// the near miss: Rhombus has `Real.at_most` and `Real.at_least`, which are
@// namespaced and so do not clash with the bare names exported here.)
@(import:
    meta_label:
      rhombus open
      lib("sweetpea-rhombus/sweetpea.rhm") open
      lib("sweetpea-rhombus/constraints.rhm") open
      lib("sweetpea-rhombus/synthesize.rhm") open)

@title{Generating and checking}

@docmodule(~open, lib("sweetpea-rhombus/synthesize.rhm"))

@doc(
  fun synthesize_trials(exp :: Experiment,
                        count :: Int = 1,
                        ~constraints: extra :: List = [],
                        ~strategy: strategy :: Symbol = #'iterate,
                        ~solver: solver :: String = "cryptominisat5",
                        ~tmp: tmp :: String = "/tmp/sp_r.cnf") :: List
){

 Up to @rhombus(count) trial sequences for @rhombus(exp). Each sequence is a
 list of trials, and each trial a list of level values parallel to the
 experiment's design, with @rhombus(#false) where a factor has no level on that
 trial.

 The @rhombus(extra) constraints are added to those the experiment declares.
 @rhombus(strategy) is @rhombus(#'iterate), @rhombus(#'random) or
 @rhombus(#'uniform); anything else is an error that names the three.
 @rhombus(#'uniform) enumerates every sequence before drawing, so it also
 takes @rhombus(~uniform_cap) (default 20000) and refuses a design with more
 sequences than that. Note what refusing costs: finding out that a design
 exceeds the cap means enumerating the cap, so the refusal arrives after
 @rhombus(~uniform_cap) solver calls, not instead of them. There is no cheaper
 way to count without a model counter. Returns fewer sequences than asked for,
 including none, when the design admits fewer.

 @rhombus(#'unigen) is SweetPea's @tt{UniGen}: approximately uniform, and the
 only strategy that samples without enumerating, so the only one that reaches a
 design above that cap. It needs the @tt{unigen} executable on @tt{PATH}
 (binaries at @tt{github.com/sweetpea-org/unigen-exe}), and takes
 @rhombus(~sampler) for its name, plus @rhombus(~epsilon) and
 @rhombus(~delta), which are passed through. Its guarantee is that each
 sequence is drawn with probability between @tt{1/((1+ε)N)} and
 @tt{(1+ε)/N}, and that this holds with probability at least @tt{1-δ}; the
 defaults are @tt{ε=0.8} and @tt{δ=0.2}, so below the enumeration cap
 @rhombus(#'uniform) is the better answer.

 The CNF carries a @deftech{sampling set} --- the DIMACS @tt{c ind}
 convention --- naming the variables a sequence is made of, and UniGen honours
 it. One sequence can have several assignments to the encoding machinery,
 because the sequential counter behind @rhombus(at_most_k) is implications
 only, so a counter variable may be true without being forced. A sampler
 drawing over whole assignments weights each sequence by how many assignments
 encode it.

 That only skews a sample where that number @italic{varies} between
 sequences --- and so far it does not. @tt{tests/cmsgen.rhm} measures CMSGen
 against UniGen over 600 draws each on two designs: a plain crossing, and a
 @rhombus(latin_square), which was the case predicted to diverge because its
 @rhombus(Choice) family could give one sequence more explanations than
 another. Neither showed a difference, and the runs were sensitive enough to
 show one: a sequence with twice the encodings of its peers would land near
 133 against 67 in the second design, where the whole observed range was
 64–83. The likely reason is that these constraints are symmetric across
 solutions, so every solution has the same number of encodings and weighting
 by them changes nothing.

 The sampling set is therefore cheap insurance rather than a demonstrated fix:
 it costs nothing, it is right in principle, and it removes the question.

 @rhombus(#'cmsgen) is SweetPea's @tt{CMSGen}, and takes @bold{no} sampling
 set --- @tt{--samples}, @tt{--seed} and @tt{--samplefile} are its whole
 interface --- so it draws uniformly over assignments rather than over
 sequences. It is the one strategy here that promises nothing: SweetPea's own
 docstring says it "might be uniform" and that the lack of correlation "would
 need to be checked independently". @tt{tests/cmsgen.rhm} does check it, on a
 design whose 24 sequences can be enumerated, and prints the spread it
 actually produced beside UniGen's on the same design --- measured rather than
 argued, because whether the slack above survives in a whole design, where the
 other constraints interact, is an empirical question.

 If you want a uniform sample and the design is small enough to enumerate,
 @rhombus(#'uniform) is exactly uniform and needs no binary at all.

}

@doc(
  fun relax(exp :: Experiment, ~drop: droppable :: List,
            ~solver: solver :: String = "cryptominisat5",
            ~tmp: tmp :: String = "/tmp/sp_r.cnf") :: Relaxed
  class Relaxed(plan, dropped)
  fun without_constraints(exp :: Experiment, names :: List) :: Experiment
){

 Relaxing produces a @italic{design}. @rhombus(relax) returns a
 @rhombus(Relaxed) whose @rhombus(plan) is an @rhombus(Experiment) with
 constraints removed and whose @rhombus(dropped) names the ones given up. That
 experiment is declared like any other, so the encoder and the checker still
 derive from one declaration, and it can be printed, synthesized from, checked
 against, exported, or relaxed again.

 @rhombus(~drop) is the constraints the caller is willing to lose,
 @italic{in the order they should be given up}. The design is tried whole,
 then without the first, then without the first two, and so on: a ladder the
 caller declared, rather than a search for a smallest set to drop, which would
 be exponential and would take the choice away from them. A constraint the
 design does not carry is an error.

 If even the fully relaxed design has no solution, that design is what comes
 back, and synthesizing from it gives no sequences --- the answer any
 impossible design gives, rather than a separate kind of failure.
 @rhombus(without_constraints) is the step on its own, by constraint name.

 This is deliberately not SweetPea's @tt{Relax}, which steps one constraint's
 @tt{k} inside the solver loop and reports afterwards what it settled on.
 That makes the design that ran different from the design that was written.

}

@doc(
  fun check_sequence(exp :: Experiment, seq :: List,
                     ~constraints: extra :: List = []) :: List
  fun mismatches(exp :: Experiment, seq :: List,
                 ~constraints: extra :: List = []) :: List
  class Mismatch(name, trials)
  fun checker_for(geom :: Geom, seq :: List)
){

 @rhombus(check_sequence) returns the names of the constraints @rhombus(seq)
 violates, and the empty list if it violates none. It reads the same
 requirements the encoder reads, so it judges every column of a design however
 deep.

 @rhombus(mismatches) is the same walk reporting more: a @rhombus(Mismatch) per
 violated constraint, carrying the name and the trials its failing requirements
 are about, sorted and without repeats. One entry per constraint, and a
 constraint's name is the call that made it, so two uses of one constraint are
 told apart by name as well as by trial.
 @rhombus(check_sequence) is this with the trials dropped, and both ask one
 question of each constraint, so neither can judge a sequence the other would
 not. Together they are SweetPea's
 @tt{sample_mismatch_experiment}, which separates factors, constraints and
 crossings into three keys; here those are all constraints, so one list covers
 the three, and the trials are something SweetPea does not report.

 Where a constraint uses a @rhombus(Choice) family the failure is reported
 under the option that fails fewest --- the most charitable reading of a
 sequence, which is the same rule that decides whether it holds at all.

 Both take @rhombus(seq) to have exactly as many trials as the design, and
 raise an error if not: a sequence of the wrong length is the wrong input
 rather than an unsatisfied constraint, and the failure was otherwise silent,
 since no requirement names a trial past the last one. A @italic{row} may be
 longer than the design, and often is --- continuous factors are appended as
 extra columns, and the design's columns are the ones read.

 @rhombus(checker_for) returns the @rhombus(is_set) predicate for a sequence
 that @rhombus(holds_in) wants, which lets a caller check one requirement on
 its own.

}

@doc(
  fun print_experiments(exp :: Experiment, trials :: List) :: Void
  fun print_trials(exp :: Experiment, seq :: List) :: Void
){

 A sequence read as a table rather than a list of lists, which is SweetPea's
 @tt{print_experiments} give or take the trial numbers. A factor with no value
 in a trial leaves its cell empty, and under @rhombus(~within) a blank line
 separates the segments.

}

@doc(
  fun geometry_of(exp :: Experiment) :: Geom
  fun count_sequences(exp :: Experiment) :: Int
  fun numbering(geom :: Geom)
){

 @rhombus(geometry_of) decides everything about the shape of a design before
 any encoding happens. It raises an error rather than guessing when a design
 does not make sense --- an empty crossing, a negative @rhombus(~min_trials), a
 strided factor in the crossing or read by another factor, a @rhombus(~start)
 earlier than the computed preamble, a weighted factor under @rhombus(~cover),
 or a crossing with no realizable combination left.

 @rhombus(count_sequences) is the factorial of the trial count: how many
 orderings exist before any requirement applies. A denominator for coverage
 figures, not a count of solutions.

 @rhombus(numbering) returns the atom-to-variable mapping and the variable
 count, and is exposed so that @tt{examples/inside_a_constraint.rhm} can show
 what a declaration produces.

}

@doc(
  fun derivation(f) :: Constraint
  fun cover_all_combinations(fs) :: Constraint
){

 The two requirements that must @italic{call} a derived level's predicate,
 which is why they live here rather than with the other constraints.

 @rhombus(derivation) ties a derived factor's level in each trial it is scored
 on to its parents' levels across the trials its window covers, handling
 @tt{else} levels and skipping trials where @rhombus(has_level) is false. It is
 applied automatically for every derived factor in a design. Like every
 constraint it is named by its call, @tt{derivation(congruency)}, which is also
 what SweetPea reports a factor mismatch as --- the factor, not the rule.

 @rhombus(cover_all_combinations) requires every @italic{realizable}
 combination of @rhombus(fs) to appear in some trial. A combination
 contradicting a derived level's predicate is not realizable and so is not
 required; one ruled out for any other reason is still required, and the design
 then has no solution. It is applied by @rhombus(~cover), and is available by
 hand when the design is already long enough.

}

@section(~tag: "ref-getting-trials-out"){Getting the trials out}

@doc(
  fun save_experiments_csv(exp :: Experiment, trials :: List,
                           ~prefix: prefix :: String = "experiment") :: List
  fun trials_to_csv(exp :: Experiment, seq :: List) :: String
){

 @rhombus(save_experiments_csv) writes one file per sequence, named
 @tt{<prefix>_<k>.csv} counting from 0, as SweetPea does. It returns the list
 of paths it wrote rather than nothing, so a caller can report or clean up.

 @rhombus(trials_to_csv) returns one sequence as CSV text, header included, for
 a caller that wants to send it somewhere other than a file.

 Both follow RFC 4180: a field holding a comma, a quote or a newline is quoted,
 and a quote inside it is doubled. A factor with no level on a trial writes an
 empty field, which is what @rhombus(print_trials) shows as an empty cell.

}

@doc(
  fun tabulate_experiments(exp :: Experiment, trials :: List,
                           ~factors: fs :: List = []) :: Void
  fun tabulation(exp :: Experiment, trials :: List,
                 ~factors: fs :: List = []) :: List
  fun column_names(exp :: Experiment) :: List
){

 @rhombus(tabulate_experiments) prints how often each combination of the named
 factors occurs across the sequences, with its share --- SweetPea's
 @tt{tabulate_experiments}. With no @rhombus(~factors) it tabulates the whole
 design.

 @rhombus(tabulation) returns the same counts as a list of
 @rhombus([combination, count]) pairs, in the order the combinations first
 occur, for a caller that wants to do something other than print.

 A trial where one of the named factors has no level --- a window factor
 inside its preamble --- is left out rather than counted under an empty value.

 @rhombus(column_names) gives the columns a trial carries, design factors
 first and then continuous ones. The printers and the CSV writer all go
 through it, so they cannot disagree about the order.

}

@doc(
  fun experiments_to_dicts(exp :: Experiment, trials :: List) :: List
){

 Each trial as a map from factor name to level value, keeping
 @rhombus(#false) for a factor with no level on that trial so the absence stays
 visible.

 SweetPea also has @tt{experiments_to_tuples} and @tt{simplify_experiments}.
 Those exist because its native form is column-major --- a dict from factor
 name to a list of values --- so a list-of-trials view has to be built. Here a
 sequence is already a list of trials, so both would be the identity and
 neither is provided.

}
