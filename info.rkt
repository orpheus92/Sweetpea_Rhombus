#lang info
(define collection "sweetpea-rhombus")
(define deps '("base" "rhombus-lib"))
(define pkg-desc "A Rhombus front end for SweetPea experiment designs")
(define version "0.1")
;; tests/ holds designs that MUST fail to compile; keep them out of the
;; package build, or `raco pkg install` reports their errors as build failures.
(define compile-omit-paths '("tests"))
(define test-omit-paths '("tests"))
;; Registers the guide and reference with Racket's documentation system, so
;; `raco docs` finds them and `raco pkg install` builds them. Added only once
;; `scribble --htmls scribblings/sweetpea.scrbl` was known to be clean: a
;; Scribble error here fails the whole package build.
(define scribblings '(("scribblings/sweetpea.scrbl" (multi-page))))
