// lisp64 - Tree-walking Lisp/Scheme evaluator in ARM64 Assembly

.section __TEXT,__text,regular,pure_instructions
.align 2

// _eval(x0 = expr, x1 = env) -> x0 = result
.globl _eval
_eval:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]

    mov x19, x0                 // expr
    mov x20, x1                 // env

    // Check tag of expr
    and x8, x19, #7
    cmp x8, #2                  // symbol?
    b.eq .Leval_sym
    cbnz x8, .Leval_self        // int or immediate -> self-evaluating

    // Heap pointer: check header
    ldr x8, [x19, #0]
    cmp x8, #1                  // CONS?
    b.ne .Leval_self

    // Application or special form: x21 = car(expr), x22 = cdr(expr)
    ldr x21, [x19, #8]
    ldr x22, [x19, #16]

    // Check special forms
    adrp x8, _sym_quote@PAGE
     ldr x8, [x8, _sym_quote@PAGEOFF]
     cmp x21, x8
    b.eq .Lsf_quote
    adrp x8, _sym_define@PAGE
    ldr x8, [x8, _sym_define@PAGEOFF]
    cmp x21, x8
    b.eq .Lsf_define
    adrp x8, _sym_lambda@PAGE
    ldr x8, [x8, _sym_lambda@PAGEOFF]
    cmp x21, x8
    b.eq .Lsf_lambda
    adrp x8, _sym_if@PAGE
        ldr x8, [x8, _sym_if@PAGEOFF]
        cmp x21, x8
    b.eq .Lsf_if
    adrp x8, _sym_begin@PAGE
     ldr x8, [x8, _sym_begin@PAGEOFF]
     cmp x21, x8
    b.eq .Lsf_begin
    adrp x8, _sym_let@PAGE
       ldr x8, [x8, _sym_let@PAGEOFF]
       cmp x21, x8
    b.eq .Lsf_let

    // Regular function call: eval operator
    mov x0, x21
    mov x1, x20
    bl _eval
    mov x21, x0                 // fn

    // Evaluate argument list
    mov x0, x22
    mov x1, x20
    bl _eval_list
    mov x22, x0                 // args

    // Apply fn to args
    mov x0, x21
    mov x1, x22
    bl _apply
    b .Leval_ret

.Leval_self:
    mov x0, x19
    b .Leval_ret

.Leval_sym:
    mov x0, x20
    mov x1, x19
    bl _env_lookup
    b .Leval_ret

// (quote x)
.Lsf_quote:
    ldr x0, [x22, #8]           // car(args)
    b .Leval_ret

// (define name expr) OR (define (name params...) body)
.Lsf_define:
    ldr x23, [x22, #8]          // target = car(args)
    ldr x24, [x22, #16]         // rest = cdr(args)
    ldr x24, [x24, #8]          // body/val_expr = car(rest)

    // Check if target is a cons cell (function shorthand)
    and x8, x23, #7
    cbnz x8, .Ldef_var
    ldr x8, [x23, #0]
    cmp x8, #1
    b.ne .Ldef_var

    // (define (f params...) body)
    ldr x21, [x23, #8]          // f = car(target)
    ldr x0, [x23, #16]          // params = cdr(target)
    mov x1, x24                 // body
    mov x2, x20                 // env (NOTE: updated below for recursion!)
    bl _make_closure
    mov x24, x0                 // closure

    // Extend global env and update closure's env for recursion
    adrp x8, _global_env@PAGE
    ldr x0, [x8, _global_env@PAGEOFF]
    mov x1, x21                 // f
    mov x2, x24                 // closure
    bl _env_extend
    adrp x8, _global_env@PAGE
    str x0, [x8, _global_env@PAGEOFF]
    str x0, [x24, #24]          // closure->env = new global_env (supports recursion!)
    mov x0, x24
    b .Leval_ret

.Ldef_var:
    mov x0, x24
    mov x1, x20
    bl _eval
    mov x2, x0                  // val
    mov x1, x23                 // name
    adrp x8, _global_env@PAGE
    ldr x0, [x8, _global_env@PAGEOFF]
    bl _env_extend
    adrp x8, _global_env@PAGE
    str x0, [x8, _global_env@PAGEOFF]
    mov x0, #0x03               // return NIL
    b .Leval_ret

// (lambda (params...) body)
.Lsf_lambda:
    ldr x0, [x22, #8]           // params
    ldr x8, [x22, #16]          // cdr
    ldr x1, [x8, #8]            // body
    mov x2, x20                 // env
    bl _make_closure
    b .Leval_ret

// (if cond then else)
.Lsf_if:
    ldr x0, [x22, #8]           // cond
    mov x1, x20
    bl _eval
    cmp x0, #0x13               // FALSE?
    b.eq .Lif_else
    cmp x0, #0x03               // NIL? (keep only #f falsey, standard Scheme)
    ldr x8, [x22, #16]          // (then else)
    ldr x0, [x8, #8]            // then
    mov x1, x20
    bl _eval
    b .Leval_ret
.Lif_else:
    ldr x8, [x22, #16]          // (then else)
    ldr x8, [x8, #16]           // (else)
    cmp x8, #0x03               // no else branch?
    b.eq .Lif_nil
    ldr x0, [x8, #8]            // else
    mov x1, x20
    bl _eval
    b .Leval_ret
.Lif_nil:
    mov x0, #0x03
    b .Leval_ret

// (begin e1 e2 ... en)
.Lsf_begin:
    mov x0, #0x03               // default NIL
.Lbegin_loop:
    cmp x22, #0x03
    b.eq .Leval_ret
    ldr x0, [x22, #8]           // expr
    mov x1, x20
    bl _eval
    ldr x22, [x22, #16]         // next
    b .Lbegin_loop

// (let ((x1 e1) (x2 e2) ...) body)
.Lsf_let:
    ldr x23, [x22, #8]          // bindings
    ldr x8, [x22, #16]
    ldr x24, [x8, #8]           // body
    mov x21, x20                // new_env = env
.Llet_loop:
    cmp x23, #0x03
    b.eq .Llet_body
    ldr x8, [x23, #8]           // (xi ei)
    ldr x19, [x8, #8]           // xi
    ldr x8, [x8, #16]
    ldr x0, [x8, #8]            // ei
    mov x1, x20                 // evaluate ei in outer env
    bl _eval
    mov x2, x0                  // val
    mov x1, x19                 // xi
    mov x0, x21                 // new_env
    bl _env_extend
    mov x21, x0
    ldr x23, [x23, #16]
    b .Llet_loop
.Llet_body:
    mov x0, x24
    mov x1, x21
    bl _eval
    b .Leval_ret

.Leval_ret:
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

// _eval_list(x0 = list, x1 = env) -> x0 = list of evaluated values
_eval_list:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    cmp x0, #0x03
    b.eq .Lel_nil
    mov x19, x0                 // list
    mov x20, x1                 // env
    ldr x0, [x19, #8]           // car
    mov x1, x20
    bl _eval
    mov x21, x0                 // head
    ldr x0, [x19, #16]          // cdr
    mov x1, x20
    bl _eval_list               // tail
    mov x1, x0
    mov x0, x21
    bl _make_cons
    b .Lel_ret
.Lel_nil:
    mov x0, #0x03
.Lel_ret:
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

// _apply(x0 = fn, x1 = args) -> x0 = result
_apply:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    mov x19, x0                 // fn
    mov x20, x1                 // args

    and x8, x19, #7
    cbnz x8, .Lapply_err
    ldr x8, [x19, #0]
    cmp x8, #3                  // BUILTIN
    b.eq .Lapply_builtin
    cmp x8, #2                  // CLOSURE
    b.eq .Lapply_closure
    b .Lapply_err

.Lapply_closure:
    ldr x21, [x19, #8]          // params
    ldr x22, [x19, #24]         // closure env
.Lbind_loop:
    cmp x21, #0x03
    b.eq .Lbind_done
    cmp x20, #0x03
    b.eq .Lbind_done
    ldr x1, [x21, #8]           // param sym
    ldr x2, [x20, #8]           // arg val
    mov x0, x22                 // env
    bl _env_extend
    mov x22, x0
    ldr x21, [x21, #16]
    ldr x20, [x20, #16]
    b .Lbind_loop
.Lbind_done:
    ldr x0, [x19, #16]          // body
    mov x1, x22                 // extended env
    bl _eval
    b .Lapply_ret

.Lapply_builtin:
    ldr x8, [x19, #8]           // fn_id
    mov x0, x20                 // args
    cmp x8, #0
     b.eq _bi_add
    cmp x8, #1
     b.eq _bi_sub
    cmp x8, #2
     b.eq _bi_mul
    cmp x8, #3
     b.eq _bi_div
    cmp x8, #4
     b.eq _bi_mod
    cmp x8, #5
     b.eq _bi_eq
    cmp x8, #6
     b.eq _bi_lt
    cmp x8, #7
     b.eq _bi_gt
    cmp x8, #8
     b.eq _bi_le
    cmp x8, #9
     b.eq _bi_ge
    cmp x8, #10
    b.eq _bi_cons
    cmp x8, #11
    b.eq _bi_car
    cmp x8, #12
    b.eq _bi_cdr
    cmp x8, #13
    b.eq _bi_list
    cmp x8, #14
    b.eq _bi_null
    cmp x8, #15
    b.eq _bi_pair
    cmp x8, #16
    b.eq _bi_nump
    cmp x8, #17
    b.eq _bi_not
    cmp x8, #18
    b.eq _bi_print

.Lapply_err:
    mov x0, #0x23
.Lapply_ret:
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

// ---------------- Built-in functions (tail-called from _apply) ----------------
// Note: _apply already saved frame, so each returns to .Lapply_ret by restoring frame.
// Simpler: just do normal epilogue directly in a helper macro or branch back.
// Here we simply restore x19-x22, fp, lr and ret from each builtin.

.macro bi_ret
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret
.endm

// (+)
_bi_add:
    mov x9, #0                  // acc = 0
.Ladd_loop:
    cmp x0, #0x03
    b.eq .Ladd_done
    ldr x10, [x0, #8]
    asr x10, x10, #3
    add x9, x9, x10
    ldr x0, [x0, #16]
    b .Ladd_loop
.Ladd_done:
    lsl x0, x9, #3
    orr x0, x0, #1
    bi_ret

// (-)
_bi_sub:
    ldr x9, [x0, #8]
    asr x9, x9, #3
    ldr x0, [x0, #16]
    cmp x0, #0x03
    b.ne .Lsub_loop
    neg x9, x9                  // unary minus
    b .Lsub_done
.Lsub_loop:
    cmp x0, #0x03
    b.eq .Lsub_done
    ldr x10, [x0, #8]
    asr x10, x10, #3
    sub x9, x9, x10
    ldr x0, [x0, #16]
    b .Lsub_loop
.Lsub_done:
    lsl x0, x9, #3
    orr x0, x0, #1
    bi_ret

// (*)
_bi_mul:
    mov x9, #1                  // acc = 1
.Lmul_loop:
    cmp x0, #0x03
    b.eq .Lmul_done
    ldr x10, [x0, #8]
    asr x10, x10, #3
    mul x9, x9, x10
    ldr x0, [x0, #16]
    b .Lmul_loop
.Lmul_done:
    lsl x0, x9, #3
    orr x0, x0, #1
    bi_ret

// (/)
_bi_div:
    ldr x9, [x0, #8]
    asr x9, x9, #3
    ldr x8, [x0, #16]
    ldr x10, [x8, #8]
    asr x10, x10, #3
    cbz x10, .Ldiv_err
    sdiv x9, x9, x10
    lsl x0, x9, #3
    orr x0, x0, #1
    bi_ret
.Ldiv_err:
    mov x0, #0x23
    bi_ret

// (mod a b)
_bi_mod:
    ldr x9, [x0, #8]
    asr x9, x9, #3
    ldr x8, [x0, #16]
    ldr x10, [x8, #8]
    asr x10, x10, #3
    cbz x10, .Lmod_err
    sdiv x11, x9, x10
    msub x9, x11, x10, x9
    lsl x0, x9, #3
    orr x0, x0, #1
    bi_ret
.Lmod_err:
    mov x0, #0x23
    bi_ret

// Comparisons
_bi_eq:
    ldr x9, [x0, #8]
    ldr x8, [x0, #16]
    ldr x10, [x8, #8]
    cmp x9, x10
    b.eq .Lcmp_t
    mov x0, #0x13
    bi_ret

_bi_lt:
    ldr x9, [x0, #8]
    asr x9, x9, #3
    ldr x8, [x0, #16]
    ldr x10, [x8, #8]
    asr x10, x10, #3
    cmp x9, x10
    b.lt .Lcmp_t
    mov x0, #0x13
    bi_ret

_bi_gt:
    ldr x9, [x0, #8]
    asr x9, x9, #3
    ldr x8, [x0, #16]
    ldr x10, [x8, #8]
    asr x10, x10, #3
    cmp x9, x10
    b.gt .Lcmp_t
    mov x0, #0x13
    bi_ret

_bi_le:
    ldr x9, [x0, #8]
    asr x9, x9, #3
    ldr x8, [x0, #16]
    ldr x10, [x8, #8]
    asr x10, x10, #3
    cmp x9, x10
    b.le .Lcmp_t
    mov x0, #0x13
    bi_ret

_bi_ge:
    ldr x9, [x0, #8]
    asr x9, x9, #3
    ldr x8, [x0, #16]
    ldr x10, [x8, #8]
    asr x10, x10, #3
    cmp x9, x10
    b.ge .Lcmp_t
    mov x0, #0x13
    bi_ret

.Lcmp_t:
    mov x0, #0x0B
    bi_ret

// (cons a b)
_bi_cons:
    ldr x9, [x0, #8]
    ldr x8, [x0, #16]
    ldr x1, [x8, #8]
    mov x0, x9
    bl _make_cons
    bi_ret

// (car p)
_bi_car:
    ldr x8, [x0, #8]
    ldr x0, [x8, #8]
    bi_ret

// (cdr p)
_bi_cdr:
    ldr x8, [x0, #8]
    ldr x0, [x8, #16]
    bi_ret

// (list ...)
_bi_list:
    bi_ret

// (null? x)
_bi_null:
    ldr x9, [x0, #8]
    cmp x9, #0x03
    b.eq .Lcmp_t
    mov x0, #0x13
    bi_ret

// (pair? x)
_bi_pair:
    ldr x9, [x0, #8]
    and x8, x9, #7
    cbnz x8, .Lpair_f
    ldr x8, [x9, #0]
    cmp x8, #1
    b.eq .Lcmp_t
.Lpair_f:
    mov x0, #0x13
    bi_ret

// (number? x)
_bi_nump:
    ldr x9, [x0, #8]
    and x8, x9, #7
    cmp x8, #1
    b.eq .Lcmp_t
    mov x0, #0x13
    bi_ret

// (not x)
_bi_not:
    ldr x9, [x0, #8]
    cmp x9, #0x13
    b.eq .Lcmp_t
    mov x0, #0x13
    bi_ret

// (println x)
_bi_print:
    ldr x0, [x0, #8]
    mov x19, x0
    bl _println_val
    mov x0, x19
    bi_ret
