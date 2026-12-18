// lisp64 - Tokenizer / Lexer in ARM64 Assembly

.section __TEXT,__text,regular,pure_instructions
.align 2

// _lexer_init(x0 = input cstr ptr)
.globl _lexer_init
_lexer_init:
    adrp x8, _lex_pos@PAGE
    str x0, [x8, _lex_pos@PAGEOFF]
    ret

// _is_delim(w0 = char) -> w0 = 1 if delimiter, 0 otherwise
_is_delim:
    cbz w0, .Ldelim_yes
    cmp w0, #' '
    b.eq .Ldelim_yes
    cmp w0, #'\t'
    b.eq .Ldelim_yes
    cmp w0, #'\n'
    b.eq .Ldelim_yes
    cmp w0, #'\r'
    b.eq .Ldelim_yes
    cmp w0, #'('
    b.eq .Ldelim_yes
    cmp w0, #')'
    b.eq .Ldelim_yes
    cmp w0, #'\''
    b.eq .Ldelim_yes
    cmp w0, #';'
    b.eq .Ldelim_yes
    mov w0, #0
    ret
.Ldelim_yes:
    mov w0, #1
    ret

// _next_token() -> x0 = token type (0=EOF, 1='(', 2=')', 3='\'', 4=INT, 5=SYM, 6=BOOL)
.globl _next_token
_next_token:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]

    adrp x19, _lex_pos@PAGE
    ldr x20, [x19, _lex_pos@PAGEOFF]

.Lskip_ws:
    ldrb w8, [x20]
    cbz w8, .Ltok_eof
    cmp w8, #' '
    b.eq .Ladv_ws
    cmp w8, #'\t'
    b.eq .Ladv_ws
    cmp w8, #'\n'
    b.eq .Ladv_ws
    cmp w8, #'\r'
    b.eq .Ladv_ws
    cmp w8, #';'
    b.eq .Lskip_comment
    b .Ltok_dispatch

.Ladv_ws:
    add x20, x20, #1
    b .Lskip_ws

.Lskip_comment:
    add x20, x20, #1
    ldrb w8, [x20]
    cbz w8, .Ltok_eof
    cmp w8, #'\n'
    b.ne .Lskip_comment
    add x20, x20, #1
    b .Lskip_ws

.Ltok_dispatch:
    cmp w8, #'('
    b.eq .Ltok_lparen
    cmp w8, #')'
    b.eq .Ltok_rparen
    cmp w8, #'\''
    b.eq .Ltok_quote
    cmp w8, #'#'
    b.eq .Ltok_bool

    // Check if integer: digit, or '-' followed by digit
    cmp w8, #'0'
    b.lt .Lcheck_neg
    cmp w8, #'9'
    b.le .Ltok_int

.Lcheck_neg:
    cmp w8, #'-'
    b.ne .Ltok_sym
    ldrb w9, [x20, #1]
    cmp w9, #'0'
    b.lt .Ltok_sym
    cmp w9, #'9'
    b.le .Ltok_int
    b .Ltok_sym

.Ltok_eof:
    str x20, [x19, _lex_pos@PAGEOFF]
    mov x0, #0
    b .Ltok_done

.Ltok_lparen:
    add x20, x20, #1
    str x20, [x19, _lex_pos@PAGEOFF]
    mov x0, #1
    b .Ltok_done

.Ltok_rparen:
    add x20, x20, #1
    str x20, [x19, _lex_pos@PAGEOFF]
    mov x0, #2
    b .Ltok_done

.Ltok_quote:
    add x20, x20, #1
    str x20, [x19, _lex_pos@PAGEOFF]
    mov x0, #3
    b .Ltok_done

.Ltok_bool:
    ldrb w9, [x20, #1]
    add x20, x20, #2
    str x20, [x19, _lex_pos@PAGEOFF]
    adrp x10, _tok_int@PAGE
    cmp w9, #'t'
    b.eq .Lbool_true
    str xzr, [x10, _tok_int@PAGEOFF]
    mov x0, #6
    b .Ltok_done
.Lbool_true:
    mov x11, #1
    str x11, [x10, _tok_int@PAGEOFF]
    mov x0, #6
    b .Ltok_done

.Ltok_int:
    mov x9, #0                  // sign = 0 (positive)
    ldrb w8, [x20]
    cmp w8, #'-'
    b.ne .Lint_digits
    mov x9, #1                  // sign = 1 (negative)
    add x20, x20, #1
.Lint_digits:
    mov x10, #0                 // acc = 0
.Lint_loop:
    ldrb w8, [x20]
    cmp w8, #'0'
    b.lt .Lint_end
    cmp w8, #'9'
    b.gt .Lint_end
    sub w8, w8, #'0'
    mov x11, #10
    mul x10, x10, x11
    add x10, x10, x8
    add x20, x20, #1
    b .Lint_loop
.Lint_end:
    cbz x9, .Lint_store
    neg x10, x10
.Lint_store:
    str x20, [x19, _lex_pos@PAGEOFF]
    adrp x11, _tok_int@PAGE
    str x10, [x11, _tok_int@PAGEOFF]
    mov x0, #4
    b .Ltok_done

.Ltok_sym:
    adrp x10, _tok_str@PAGE
    str x20, [x10, _tok_str@PAGEOFF]
    mov x11, #0                 // len = 0
.Lsym_loop:
    ldrb w0, [x20]
    bl _is_delim
    cbnz w0, .Lsym_end
    add x20, x20, #1
    add x11, x11, #1
    b .Lsym_loop
.Lsym_end:
    str x20, [x19, _lex_pos@PAGEOFF]
    adrp x10, _tok_len@PAGE
    str x11, [x10, _tok_len@PAGEOFF]
    mov x0, #5

.Ltok_done:
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

.section __DATA,__data
.align 3
.globl _lex_pos
_lex_pos:   .quad 0
.globl _tok_int
_tok_int:   .quad 0
.globl _tok_str
_tok_str:   .quad 0
.globl _tok_len
_tok_len:   .quad 0
