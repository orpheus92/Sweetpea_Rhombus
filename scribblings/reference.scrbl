#lang rhombus/scribble/manual

@// `~style: #'toc` is what splits this part's children onto their own pages.
@// Without it the whole reference -- all three modules, every entry -- renders
@// as one 300KB page, which is what it was doing.
@title(~tag: "reference", ~style: #'toc){Reference}

@local_table_of_contents()

@// Each module's reference is its own file, so each becomes its own page.
@// Keeping all three in one file puts every binding on a single page, which
@// makes the sidebar list all 48 of them plus every class field at once.

@include_section("ref-notation.scrbl")
@include_section("ref-constraints.scrbl")
@include_section("ref-synthesize.scrbl")
