// lisp64 - CLI entry point & REPL in ARM64 Assembly

.section __TEXT,__text,regular,pure_instructions
.align 2

// _eval_all(x0 = source cstr, x1 = print_each (0 or 1)) -> x0 = last result
_eval_all:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]

    mov x19, x1                 // print_each flag
    mov x20, #0x03              // last_val = NIL
    bl _lexer_init

.Leval_all_loop:
    bl _parse
    cmp x0, #0x1B               // EOF_V?
    b.eq .Leval_all_done
    cmp x0, #0x23               // ERR_V?
    b.eq .Leval_all_err

    adrp x8, _global_env@PAGE
    ldr x1, [x8, _global_env@PAGEOFF]
    bl _eval
    mov x20, x0
    cbz x19, .Leval_all_loop
    bl _println_val
    b .Leval_all_loop

.Leval_all_err:
    adrp x0, _s_parse_err@PAGE
    add x0, x0, _s_parse_err@PAGEOFF
    bl _puts
    mov x20, #0x23

.Leval_all_done:
    mov x0, x20
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

.globl _main
_main:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]

    mov x19, x0                 // argc
    mov x20, x1                 // argv

    bl _runtime_init

    // Check argc
    cmp x19, #1
    b.le .Lrepl

    // Check for -e "<expr>"
    ldr x21, [x20, #8]          // argv[1]
    ldrb w8, [x21, #0]
    cmp w8, #'-'
    b.ne .Lrun_file
    ldrb w8, [x21, #1]
    cmp w8, #'e'
    b.ne .Lrun_file
    ldrb w8, [x21, #2]
    cbnz w8, .Lrun_file

    cmp x19, #3
    b.lt .Lusage
    ldr x0, [x20, #16]          // argv[2]
    mov x1, #1                  // print each result
    bl _eval_all
    mov w0, #0
    b .Lexit

.Lrun_file:
    mov x0, x21                 // filename
    adrp x1, _s_rb@PAGE
    add x1, x1, _s_rb@PAGEOFF
    bl _fopen
    cbz x0, .Lfile_err
    mov x21, x0                 // FILE*

    // Allocate 256 KB buffer
    movz x0, #0x0000
    movk x0, #0x0004, lsl #16
    bl _malloc
    mov x22, x0                 // buf

    mov x0, x22                 // ptr
    mov x1, #1                  // size
    movz x2, #0xFFFC
    movk x2, #0x0003, lsl #16   // 262140 bytes
    mov x3, x21                 // FILE*
    bl _fread
    strb wzr, [x22, x0]         // null-terminate

    mov x0, x21
    bl _fclose

    mov x0, x22
    mov x1, #0                  // rely on println or final print
    bl _eval_all
    mov w0, #0
    b .Lexit

.Lfile_err:
    adrp x0, _s_open_err@PAGE
    add x0, x0, _s_open_err@PAGEOFF
    bl _puts
    mov w0, #1
    b .Lexit

.Lusage:
    adrp x0, _s_usage@PAGE
    add x0, x0, _s_usage@PAGEOFF
    bl _puts
    mov w0, #1
    b .Lexit

.Lrepl:
    adrp x0, _s_banner@PAGE
    add x0, x0, _s_banner@PAGEOFF
    bl _puts

    mov x0, #4096
    bl _malloc
    mov x21, x0                 // line buffer

.Lrepl_loop:
    adrp x0, _s_prompt@PAGE
    add x0, x0, _s_prompt@PAGEOFF
    bl _printf

    // Flush stdout
    adrp x8, ___stdoutp@GOTPAGE
    ldr x8, [x8, ___stdoutp@GOTPAGEOFF]
    ldr x0, [x8]
    bl _fflush

    // fgets(buf, 4096, stdin)
    mov x0, x21
    mov x1, #4096
    adrp x8, ___stdinp@GOTPAGE
    ldr x8, [x8, ___stdinp@GOTPAGEOFF]
    ldr x2, [x8]
    bl _fgets
    cbz x0, .Lrepl_eof

    mov x0, x21
    mov x1, #1
    bl _eval_all
    b .Lrepl_loop

.Lrepl_eof:
    mov w0, #'\n'
    bl _putchar
    mov w0, #0

.Lexit:
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

.section __TEXT,__cstring,cstring_literals
_s_banner:    .asciz "lisp64 v0.1.0 - ARM64 Assembly Lisp/Scheme Interpreter\nType expressions or Ctrl-D to exit."
_s_prompt:    .asciz "lisp64> "
_s_rb:        .asciz "rb"
_s_open_err:  .asciz "error: could not open file"
_s_parse_err: .asciz "error: syntax error"
_s_usage:     .asciz "usage: lisp64 [-e expr | file.l64]"
