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

@title{The notation}

@docmodule(~open, lib("sweetpea-rhombus/sweetpea.rhm"))

@doc(
  defn.macro 'factor $name: [$level, ...]'
  defn.macro 'factor $name($parent, ...) $shape: [$derived_level, ...]'
){

 Declares a factor and binds it to @rhombus(name), which also becomes a
 namespace holding each level's name --- so @rhombus(color.red) is a checked
 reference to a level of @rhombus(color). A level listed twice is rejected,
 since the crossing counts levels and a duplicate would quietly change how many
 trials a design has.

 In the first form each @rhombus(level) is a string, optionally followed by
 @rhombus(~weight) and an integer. A level of weight @italic{w} is combined
 @italic{w} times with each combination of the other crossed factors' levels,
 which is SweetPea's @tt{Level(name, weight=w)}.

 The second form declares a derived factor over the given parents, where
 @rhombus(shape) is any combination of @rhombus(~width), @rhombus(~stride) and
 @rhombus(~start). Each @rhombus(derived_level) is either a predicate over
 parent values or an @tt{else} level:

 @rhombusblock(
   derived con(a, b): a == b
   else plain
 )

 A predicate takes @rhombus(~width) values per parent, parent by parent in
 declaration order and oldest trial first, so at width 2 over two parents it
 takes four. The count is checked when the module is compiled.

}

@doc(
  defn.macro 'experiment $name:
                $clause
                ...'

  grammar clause
  | ~design: $factor_list
  | ~cross: $factor_list_or_lists
  | ~within: $factor_or_list
  | ~within: $factor_or_list ~in_order
  | ~constraints: $constraint_list
  | ~min_trials: $int_expr
  | ~cover: $factor_list
  | ~require_complete_crossing: $bool_expr
  | ~mode: $symbol_expr
  | ~alignment: $symbol_expr
  | ~continuous: $continuous_list
){

 Declares an experiment and binds it to @rhombus(name). Only @rhombus(~design)
 and @rhombus(~cross) are required, and the clauses may be written in any
 order. An unrecognized clause does not compile, so @rhombus(~min_trial) for
 @rhombus(~min_trials) is caught rather than ignored.

 @rhombus(~design) is everything a trial carries and @rhombus(~cross) is what
 must be balanced; the design may be the wider of the two, and a factor in it
 but not the crossing varies freely. A factor crossed but absent from the
 design does not compile.

 @rhombus(~within) holds a factor constant across each instance of the inner
 design, which is SweetPea's @tt{Nest}. Given a list, a segment holds one
 combination of those factors constant, and the combinations rather than the
 individual levels are what gets crossed over the segments.
 @rhombus(~in_order) then takes them in declaration order, which is SweetPea's
 @tt{Sequential}.

 @rhombus(~min_trials) lengthens each segment; a segment always holds at least
 one full crossing, and the keyword can only ask for more. @rhombus(~cover) is
 SweetPea's @tt{CoverAllCombinations}. Both are keywords rather than
 constraints because both change how many trials exist, which is geometry
 rather than a condition on an assignment.

 @rhombus(~cross) takes a list of factors, or a list of such lists when the
 design has several crossings to balance at once --- SweetPea's
 @tt{MultiCrossBlock}. Each is balanced over its own combinations, and the
 block is as long as the largest needs.

 @rhombus(~mode) is SweetPea's @tt{RepeatMode}. @rhombus(#'equal), the
 default, refuses crossings of different sizes, as @tt{MultiCrossBlock} does.
 @rhombus(#'weight) lets a smaller crossing repeat to fill the block, each of
 its combinations appearing at most the ceiling of the trial count over its
 size.

 @rhombus(#'repeat) is @tt{RepeatMode.REPEAT}, which SweetPea reaches through
 its @tt{Repeat} and @tt{Merge} blocks. Each crossing is divided into
 repetitions of @italic{its own} size and each repetition is balanced on its
 own, rather than balancing over the whole block: the design becomes the
 crossing, run again. Crossing four combinations against two, the first comes
 round every four trials and the second every two. The trial count need not be
 a whole number of repetitions --- a trailing partial one holds distinct
 combinations without holding all of them, by the same floor and ceiling
 bounds. It composes with @rhombus(~within), which says where a segment ends
 while @rhombus(#'repeat) says how often each crossing comes round inside one.

 No block type corresponds to @tt{Repeat} or @tt{Merge}. Both re-create a
 block with the mode changed, constraints added and crossings concatenated,
 and all three of those are clauses here.

 @rhombus(~alignment) is SweetPea's @tt{AlignmentMode}, and also bears only
 on several crossings. @rhombus(#'equal), the default, requires their
 preambles to agree and refuses otherwise. @rhombus(#'post_preamble) starts
 every crossing after the longest preamble. @rhombus(#'parallel_start) lets
 each begin at its own, so the block need only be as long as the most
 demanding crossing counted from trial 0, which can be shorter.

 @rhombus(~continuous) lists the continuous factors a trial carries. They are
 kept out of @rhombus(~design) because they are never crossed, constrained or
 encoded --- see @rhombus(continuous).

 @rhombus(~require_complete_crossing) defaults to true, as @tt{CrossBlock}
 does. Set it to false to drop the crossed combinations that cannot occur and
 cross what is left.

}

@doc(
  class Factor(name, levels, params, width, weights, stride, start)
  class Experiment(name, design, cross, constraints, within, in_order,
                   min_trials, cover, complete_crossing)
  class DerivedLevel(name, arity, predicate)
){

 What the declaration forms expand to. @rhombus(params) is empty for a basic
 factor and holds the parent factors for a derived one. An @tt{else} level is
 a @rhombus(DerivedLevel) with arity 0 and @rhombus(#false) for its predicate,
 which @rhombus(derivation) reads as "holds when none of the others does".

 Because a @rhombus(factor) declaration binds a namespace as well as a value,
 read a field through the class --- @rhombus(Factor.levels(color)) rather than
 @rhombus(color.levels).

}

@doc(
  class Continuous(name, deps, draw)
  fun continuous(name :: String, d :: Dist) :: Continuous
){

 A factor whose value in a trial is a number drawn from a distribution rather
 than a level chosen by the solver --- SweetPea's @tt{ContinuousFactor}.

 @rhombus(deps) names the factors whose values in the same trial are handed to
 the sampler, in order; it is empty for every distribution but
 @rhombus(custom). A dependency may be a design factor or a continuous factor
 declared earlier in @rhombus(~continuous); naming a later one is an error,
 since its value does not exist yet.

 Continuous columns follow the design columns in each trial, in declaration
 order. They are drawn afresh for every sequence, under every strategy.

}

@doc(
  class Win(factor, width, stride, start)
  fun window(f :: Continuous, width :: Int,
             ~stride: stride :: Int = 1,
             ~start: start = #false) :: Win
){

 SweetPea's @tt{ContinuousFactorWindow}: a dependency that hands over the last
 @rhombus(width) values of a continuous factor rather than only this trial's.
 The slots arrive as a list, oldest first --- SweetPea keys them by negative
 offset instead, with 0 for the current trial.

 @rhombus(~start) defaults to @rhombus(width - 1), the earliest trial at which
 the window fits, and an earlier one is refused. A window yields nothing before
 its start, off its stride, or where it would reach back past the first trial,
 and a continuous factor reading it then has no value on that trial either ---
 an empty cell when printed, an empty field in CSV.

 Only a continuous factor can be windowed, as in SweetPea.

}

@doc(
  fun uniform(lo :: Real, hi :: Real) :: Dist
  fun gaussian(mean :: Real, sigma :: Real) :: Dist
  fun exponential(rate :: Real) :: Dist
  fun log_normal(mean :: Real, sigma :: Real) :: Dist
  fun custom(deps :: List, f) :: Dist
){

 SweetPea's five @tt{Distribution} classes. @rhombus(gaussian) is Box-Muller
 over two uniform draws; @rhombus(exponential) is inverse-transform, and
 refuses a rate at or below zero.

 @rhombus(custom) takes the factors to read and a function of their values, so
 a continuous factor can follow from the trial rather than be drawn for it:

 @rhombusblock(
   custom([task, isi], fun (t, i): if t == "go" | 10.0 * i | 0.0)
 )

}

@doc(
  fun level_value(l)
){

 The string value of a level, whether it is a plain string or a
 @rhombus(DerivedLevel).

}

