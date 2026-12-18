// lisp64 - Recursive-descent S-expression parser in ARM64 Assembly

.section __TEXT,__text,regular,pure_instructions
.align 2

// _parse() -> x0 = tagged AST value (or EOF_V 0x1B on EOF, ERR_V 0x23 on syntax error)
.globl _parse
_parse:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _next_token
    bl _parse_from_tok
    ldp x29, x30, [sp], #16
    ret

// _parse_from_tok(x0 = token type) -> x0 = value
_parse_from_tok:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]

    cmp x0, #0                  // EOF
    b.eq .Lp_eof
    cmp x0, #1                  // '('
    b.eq .Lp_list
    cmp x0, #2                  // unexpected ')'
    b.eq .Lp_err
    cmp x0, #3                  // '\''
    b.eq .Lp_quote
    cmp x0, #4                  // INT
    b.eq .Lp_int
    cmp x0, #5                  // SYM
    b.eq .Lp_sym
    cmp x0, #6                  // BOOL
    b.eq .Lp_bool
    b .Lp_err

.Lp_eof:
    mov x0, #0x1B               // EOF_V
    b .Lp_ret

.Lp_err:
    mov x0, #0x23               // ERR_V
    b .Lp_ret

.Lp_int:
    adrp x8, _tok_int@PAGE
    ldr x0, [x8, _tok_int@PAGEOFF]
    lsl x0, x0, #3
    orr x0, x0, #1              // fixnum tag
    b .Lp_ret

.Lp_bool:
    adrp x8, _tok_int@PAGE
    ldr x8, [x8, _tok_int@PAGEOFF]
    cbz x8, .Lp_false
    mov x0, #0x0B               // TRUE
    b .Lp_ret
.Lp_false:
    mov x0, #0x13               // FALSE
    b .Lp_ret

.Lp_sym:
    adrp x8, _tok_str@PAGE
    ldr x0, [x8, _tok_str@PAGEOFF]
    adrp x8, _tok_len@PAGE
    ldr x1, [x8, _tok_len@PAGEOFF]
    bl _intern_sym
    b .Lp_ret

.Lp_quote:
    bl _parse                   // x0 = quoted expr
    mov x1, #0x03               // NIL
    bl _make_cons               // (expr)
    mov x1, x0
    adrp x8, _sym_quote@PAGE
    ldr x0, [x8, _sym_quote@PAGEOFF]
    bl _make_cons               // (quote expr)
    b .Lp_ret

.Lp_list:
    bl _parse_list_tail
    b .Lp_ret

.Lp_ret:
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

// _parse_list_tail() -> x0 = list cons or NIL
_parse_list_tail:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]

    bl _next_token
    cmp x0, #2                  // ')'
    b.eq .Lpl_nil
    cmp x0, #0                  // EOF before ')'
    b.eq .Lpl_err

    bl _parse_from_tok          // head
    mov x19, x0
    bl _parse_list_tail         // tail
    mov x1, x0
    mov x0, x19
    bl _make_cons
    b .Lpl_ret

.Lpl_nil:
    mov x0, #0x03               // NIL
    b .Lpl_ret

.Lpl_err:
    mov x0, #0x23               // ERR_V

.Lpl_ret:
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret
