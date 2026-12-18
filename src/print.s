// lisp64 - S-expression printer in ARM64 Assembly

.section __TEXT,__text,regular,pure_instructions
.align 2

// _print_val(x0 = tagged value)
.globl _print_val
_print_val:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0

    and x8, x19, #7             // tag = val & 7
    cbz x8, .Lpv_ptr
    cmp x8, #1
    b.eq .Lpv_int
    cmp x8, #2
    b.eq .Lpv_sym
    b .Lpv_imm

.Lpv_int:
    asr x8, x19, #3             // unbox signed 61-bit integer
    adrp x0, _fmt_int@PAGE
    add x0, x0, _fmt_int@PAGEOFF
    sub sp, sp, #16
    str x8, [sp]
    bl _printf
    add sp, sp, #16
    b .Lpv_done

.Lpv_sym:
    mov x0, x19
    bl _sym_name
    mov x19, x0
    adrp x0, _fmt_str@PAGE
    add x0, x0, _fmt_str@PAGEOFF
    sub sp, sp, #16
    str x19, [sp]
    bl _printf
    add sp, sp, #16
    b .Lpv_done

.Lpv_imm:
    cmp x19, #0x03
    b.eq .Lpv_nil
    cmp x19, #0x0B
    b.eq .Lpv_true
    cmp x19, #0x13
    b.eq .Lpv_false
    cmp x19, #0x23
    b.eq .Lpv_err
    b .Lpv_done

// Helper: _print_cstr(x0 = cstr ptr) using printf("%s", s)
_print_cstr:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    sub sp, sp, #16
    str x0, [sp]
    adrp x0, _fmt_str@PAGE
    add x0, x0, _fmt_str@PAGEOFF
    bl _printf
    add sp, sp, #16
    ldp x29, x30, [sp], #16
    ret

.Lpv_nil:
    adrp x0, _s_nil@PAGE
    add x0, x0, _s_nil@PAGEOFF
    bl _print_cstr
    b .Lpv_done
.Lpv_true:
    adrp x0, _s_true@PAGE
    add x0, x0, _s_true@PAGEOFF
    bl _print_cstr
    b .Lpv_done
.Lpv_false:
    adrp x0, _s_false@PAGE
    add x0, x0, _s_false@PAGEOFF
    bl _print_cstr
    b .Lpv_done
.Lpv_err:
    adrp x0, _s_err@PAGE
    add x0, x0, _s_err@PAGEOFF
    bl _print_cstr
    b .Lpv_done

.Lpv_ptr:
    ldr x8, [x19, #0]           // header word
    cmp x8, #1
    b.eq .Lpv_cons
    cmp x8, #2
    b.eq .Lpv_closure
    cmp x8, #3
    b.eq .Lpv_builtin
    b .Lpv_done

.Lpv_closure:
    adrp x0, _s_clos@PAGE
    add x0, x0, _s_clos@PAGEOFF
    bl _print_cstr
    b .Lpv_done
.Lpv_builtin:
    adrp x0, _s_builtin@PAGE
    add x0, x0, _s_builtin@PAGEOFF
    bl _print_cstr
    b .Lpv_done

.Lpv_cons:
    mov w0, #'('
    bl _putchar
    mov x20, x19
.Lpv_list_loop:
    ldr x0, [x20, #8]           // car
    bl _print_val
    ldr x20, [x20, #16]         // cdr
    cmp x20, #0x03              // NIL?
    b.eq .Lpv_list_end
    // Check if cdr is a cons cell
    and x8, x20, #7
    cbnz x8, .Lpv_dotted
    ldr x8, [x20, #0]
    cmp x8, #1
    b.ne .Lpv_dotted
    mov w0, #' '
    bl _putchar
    b .Lpv_list_loop
.Lpv_dotted:
    adrp x0, _s_dot@PAGE
    add x0, x0, _s_dot@PAGEOFF
    bl _printf
    mov x0, x20
    bl _print_val
.Lpv_list_end:
    mov w0, #')'
    bl _putchar

.Lpv_done:
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

// _println_val(x0 = tagged value)
.globl _println_val
_println_val:
    stp x29, x30, [sp, #-16]!
    mov x29, sp
    bl _print_val
    mov w0, #'\n'
    bl _putchar
    ldp x29, x30, [sp], #16
    ret

.section __TEXT,__cstring,cstring_literals
_fmt_int:   .asciz "%lld"
_fmt_str:   .asciz "%s"
_s_nil:     .asciz "()"
_s_true:    .asciz "#t"
_s_false:   .asciz "#f"
_s_err:     .asciz "<error>"
_s_clos:    .asciz "<closure>"
_s_builtin: .asciz "<builtin>"
_s_dot:     .asciz " . "
