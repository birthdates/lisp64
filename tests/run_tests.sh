#!/usr/bin/env bash
set -euo pipefail

BIN="./build/lisp64"
PASS=0
FAIL=0

assert_eq() {
    local expr="$1"
    local expected="$2"
    local actual
    actual="$("$BIN" -e "$expr")"
    if [ "$actual" = "$expected" ]; then
        echo "  [PASS] $expr => $actual"
        PASS=$((PASS + 1))
    else
        echo "  [FAIL] $expr => expected '$expected', got '$actual'"
        FAIL=$((FAIL + 1))
    fi
}

echo "Running lisp64 test suite..."

# Arithmetic
assert_eq "(+ 1 2 3 4)" "10"
assert_eq "(- 10 3 2)" "5"
assert_eq "(- 7)" "-7"
assert_eq "(* 2 3 4)" "24"
assert_eq "(/ 20 4)" "5"
assert_eq "(mod 17 5)" "2"

# Comparisons & booleans
assert_eq "(= 5 5)" "#t"
assert_eq "(= 5 6)" "#f"
assert_eq "(< 3 4)" "#t"
assert_eq "(> 3 4)" "#f"
assert_eq "(<= 4 4)" "#t"
assert_eq "(>= 3 4)" "#f"
assert_eq "(not #f)" "#t"
assert_eq "(not #t)" "#f"

# Lists & predicates
assert_eq "(car (list 1 2 3))" "1"
assert_eq "(cdr (list 1 2 3))" "(2 3)"
assert_eq "(cons 0 (list 1 2))" "(0 1 2)"
assert_eq "(null? '())" "#t"
assert_eq "(pair? (list 1 2))" "#t"
assert_eq "(number? 42)" "#t"
assert_eq "(quote (a b c))" "(a b c)"

# Conditionals, let, begin
assert_eq "(if (< 1 2) 100 200)" "100"
assert_eq "(if (> 1 2) 100 200)" "200"
assert_eq "(let ((x 10) (y 32)) (+ x y))" "42"
assert_eq "(begin 1 2 (+ 40 2))" "42"

# Closures & recursion
OUT_ADD="$("$BIN" -e "(define (make-adder x) (lambda (y) (+ x y))) (define add5 (make-adder 5)) (add5 7)" | tail -n 1)"
if [ "$OUT_ADD" = "12" ]; then
    echo "  [PASS] closure (add5 7) => 12"
    PASS=$((PASS + 1))
else
    echo "  [FAIL] closure (add5 7) => expected '12', got '$OUT_ADD'"
    FAIL=$((FAIL + 1))
fi
OUT="$("$BIN" examples/fibonacci.l64 | tr '\n' ' ' | sed 's/ $//')"
if [ "$OUT" = "0 1 5 55 610 6765" ]; then
    echo "  [PASS] examples/fibonacci.l64 => $OUT"
    PASS=$((PASS + 1))
else
    echo "  [FAIL] examples/fibonacci.l64 => expected '0 1 5 55 610 6765', got '$OUT'"
    FAIL=$((FAIL + 1))
fi

OUT2="$("$BIN" examples/closures.l64 | tr '\n' ' ' | sed 's/ $//')"
if [ "$OUT2" = "15 42 (1 4 9 16 25 36) (2 4 6)" ]; then
    echo "  [PASS] examples/closures.l64 => $OUT2"
    PASS=$((PASS + 1))
else
    echo "  [FAIL] examples/closures.l64 => expected '15 42 (1 4 9 16 25 36) (2 4 6)', got '$OUT2'"
    FAIL=$((FAIL + 1))
fi

echo ""
echo "Results: $PASS passed, $FAIL failed"
[ "$FAIL" -eq 0 ]
