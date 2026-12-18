# lisp64

[![CI](https://github.com/birthdates/lisp64/actions/workflows/ci.yml/badge.svg)](https://github.com/birthdates/lisp64/actions/workflows/ci.yml)
[![License: GPL v3](https://img.shields.io/badge/License-GPLv3-blue.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/platform-macOS%20ARM64-lightgrey.svg)](#requirements)

**lisp64** is a Lisp/Scheme interpreter written entirely in **ARM64 Assembly** for Apple Silicon (macOS Mach-O / AAPCS64). It features 64-bit tagged values, a 16 MB bump-allocated arena, interned symbols, lexical closures, recursion, higher-order functions, an interactive REPL, and file/CLI execution — with zero external dependencies beyond libc.

![lisp64 REPL Preview](assets/preview-repl.svg)

![lisp64 Execution Pipeline and Value Tagging](assets/preview-arch.svg)

## Features

- **100% ARM64 Assembly core** (`src/core.s`, `src/lexer.s`, `src/parser.s`, `src/eval.s`, `src/print.s`, `src/main.s`)
- **64-bit tagged values**: 61-bit signed fixnums, interned symbols, immediate constants (`()`, `#t`, `#f`), and 8-byte aligned heap objects (`CONS`, `CLOSURE`, `BUILTIN`)
- **Special forms**: `quote` (`'`), `define` (variables and function shorthand `(define (f x ...) body)`), `lambda`, `if`, `begin`, `let`
- **Lexical closures & recursion**: first-class functions capturing their defining environment, with recursive `define` self-binding
- **19 built-in primitives**:
  - Arithmetic: `+`, `-` (unary & n-ary), `*`, `/`, `mod`
  - Comparisons & logic: `=`, `<`, `>`, `<=`, `>=`, `not`
  - Lists & predicates: `cons`, `car`, `cdr`, `list`, `null?`, `pair?`, `number?`
  - I/O: `println`
- **Multiple run modes**: interactive REPL, `-e "<expr>"` one-liners, and `.l64` script files

## Requirements

- macOS on Apple Silicon (`arm64`)
- Xcode Command Line Tools (`clang` and `make`)

## Quick Start

```bash
# Build, run all 28 tests, and run the Fibonacci & Closures demos
make && make test && make demo
```

Or run `lisp64` directly:

```bash
# Evaluate a single expression
./build/lisp64 -e "(+ 1 2 3 4)"

# Run a script file
./build/lisp64 examples/fibonacci.l64
./build/lisp64 examples/closures.l64

# Start the interactive REPL
./build/lisp64
```

## Example: Closures & Higher-Order Functions

```scheme
(define (make-adder x)
  (lambda (y) (+ x y)))

(define add10 (make-adder 10))
(println (add10 32)) ; => 42

(define (map f xs)
  (if (null? xs)
      '()
      (cons (f (car xs)) (map f (cdr xs)))))

(println (map (lambda (n) (* n n)) (list 1 2 3 4 5 6)))
; => (1 4 9 16 25 36)
```

## Project Layout

```
lisp64/
├── src/
│   ├── core.s      # Tagged values, 16 MB arena, symbol interning, environments
│   ├── lexer.s     # Tokenizer (parens, quotes, ints, symbols, booleans, comments)
│   ├── parser.s    # Recursive-descent S-expression AST parser
│   ├── eval.s      # Evaluator, special forms, closures, and 19 built-ins
│   ├── print.s     # S-expression pretty printer
│   └── main.s      # CLI entry point (-e, file runner, REPL)
├── examples/
│   ├── fibonacci.l64
│   └── closures.l64
├── tests/
│   └── run_tests.sh
├── assets/
│   ├── preview-repl.svg
│   └── preview-arch.svg
├── .github/workflows/ci.yml
├── Makefile
└── LICENSE
```

## License

This project is licensed under the **GNU General Public License v3.0 (GPL-3.0)**. See [LICENSE](LICENSE) for the full text.
