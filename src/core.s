// lisp64 - Core runtime, tagged values, arena allocator, symbol table & environments
// Target: macOS ARM64 (AAPCS64, Mach-O)

.section __TEXT,__text,regular,pure_instructions
.align 2

// Value tags (low 3 bits):
//   000 (0): heap pointer (header word at [ptr]: 1=CONS, 2=CLOSURE, 3=BUILTIN)
//   001 (1): fixnum       ((n << 3) | 1)
//   010 (2): symbol       ((id << 3) | 2)
//   011 (3): immediate    NIL=0x03, TRUE=0x0B, FALSE=0x13, EOF=0x1B, ERR=0x23

.globl _runtime_init
_runtime_init:
    stp x29, x30, [sp, #-16]!
    mov x29, sp

    // Allocate 16 MB heap arena
    movz x0, #0x0000
    movk x0, #0x0100, lsl #16   // 16 * 1024 * 1024 = 0x01000000
    bl _malloc
    adrp x8, _heap_base@PAGE
    str x0, [x8, _heap_base@PAGEOFF]
    adrp x8, _heap_ptr@PAGE
    str x0, [x8, _heap_ptr@PAGEOFF]

    // Allocate 64 KB symbol string pool
    movz x0, #0x0000
    movk x0, #0x0001, lsl #16   // 65536
    bl _malloc
    adrp x8, _sym_pool@PAGE
    str x0, [x8, _sym_pool@PAGEOFF]
    adrp x8, _sym_pool_ptr@PAGE
    str x0, [x8, _sym_pool_ptr@PAGEOFF]

    // Initialize symbol count = 0
    adrp x8, _sym_count@PAGE
    str xzr, [x8, _sym_count@PAGEOFF]

    // Initialize global env = NIL (0x03)
    mov x0, #0x03
    adrp x8, _global_env@PAGE
    str x0, [x8, _global_env@PAGEOFF]

    // Register built-in symbols and functions
    bl _init_builtins

    ldp x29, x30, [sp], #16
    ret

// _heap_alloc(x0 = bytes) -> x0 = 8-byte aligned pointer
.globl _heap_alloc
_heap_alloc:
    add x0, x0, #7
    and x0, x0, #~7             // align up to 8 bytes
    adrp x8, _heap_ptr@PAGE
    ldr x9, [x8, _heap_ptr@PAGEOFF]
    add x10, x9, x0
    str x10, [x8, _heap_ptr@PAGEOFF]
    mov x0, x9
    ret

// _make_cons(x0 = car, x1 = cdr) -> x0 = cons ptr
.globl _make_cons
_make_cons:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x0
    mov x20, x1
    mov x0, #24
    bl _heap_alloc
    mov x8, #1                  // header = CONS
    str x8, [x0, #0]
    str x19, [x0, #8]           // car
    str x20, [x0, #16]          // cdr
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

// _make_closure(x0 = params, x1 = body, x2 = env) -> x0 = closure ptr
.globl _make_closure
_make_closure:
    stp x29, x30, [sp, #-48]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    str x21, [sp, #32]
    mov x19, x0
    mov x20, x1
    mov x21, x2
    mov x0, #32
    bl _heap_alloc
    mov x8, #2                  // header = CLOSURE
    str x8, [x0, #0]
    str x19, [x0, #8]           // params
    str x20, [x0, #16]          // body
    str x21, [x0, #24]          // env
    ldr x21, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #48
    ret

// _make_builtin(x0 = id) -> x0 = builtin ptr
.globl _make_builtin
_make_builtin:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    mov x0, #16
    bl _heap_alloc
    mov x8, #3                  // header = BUILTIN
    str x8, [x0, #0]
    str x19, [x0, #8]           // fn_id
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

// _intern_sym(x0 = cstr_ptr, x1 = len) -> x0 = tagged symbol ((id << 3) | 2)
.globl _intern_sym
_intern_sym:
    stp x29, x30, [sp, #-64]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    stp x21, x22, [sp, #32]
    stp x23, x24, [sp, #48]

    mov x19, x0                 // input ptr
    mov x20, x1                 // input len

    adrp x21, _sym_table@PAGE
    add x21, x21, _sym_table@PAGEOFF
    adrp x8, _sym_count@PAGE
    ldr x22, [x8, _sym_count@PAGEOFF]
    mov x23, #0                 // i = 0

.Lintern_loop:
    cmp x23, x22
    b.ge .Lintern_add
    ldr x24, [x21, x23, lsl #3] // table[i] (cstr)
    // compare len bytes + null terminator
    mov x9, #0
.Lintern_cmp:
    cmp x9, x20
    b.ge .Lintern_cmp_end
    ldrb w10, [x19, x9]
    ldrb w11, [x24, x9]
    cmp w10, w11
    b.ne .Lintern_next
    add x9, x9, #1
    b .Lintern_cmp
.Lintern_cmp_end:
    ldrb w11, [x24, x9]
    cbz w11, .Lintern_found
.Lintern_next:
    add x23, x23, #1
    b .Lintern_loop

.Lintern_found:
    lsl x0, x23, #3
    orr x0, x0, #2
    b .Lintern_ret

.Lintern_add:
    // Copy string into _sym_pool_ptr
    adrp x8, _sym_pool_ptr@PAGE
    ldr x24, [x8, _sym_pool_ptr@PAGEOFF]
    mov x9, #0
.Lintern_copy:
    cmp x9, x20
    b.ge .Lintern_copy_done
    ldrb w10, [x19, x9]
    strb w10, [x24, x9]
    add x9, x9, #1
    b .Lintern_copy
.Lintern_copy_done:
    strb wzr, [x24, x9]
    add x9, x9, #1
    add x10, x24, x9
    str x10, [x8, _sym_pool_ptr@PAGEOFF]

    // Store in _sym_table[count]
    str x24, [x21, x22, lsl #3]
    add x9, x22, #1
    adrp x8, _sym_count@PAGE
    str x9, [x8, _sym_count@PAGEOFF]

    lsl x0, x22, #3
    orr x0, x0, #2

.Lintern_ret:
    ldp x23, x24, [sp, #48]
    ldp x21, x22, [sp, #32]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #64
    ret

// _intern_cstr(x0 = null-terminated cstr) -> x0 = tagged symbol
.globl _intern_cstr
_intern_cstr:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0
    bl _strlen
    mov x1, x0
    mov x0, x19
    bl _intern_sym
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

// _sym_name(x0 = tagged symbol) -> x0 = cstr ptr
.globl _sym_name
_sym_name:
    lsr x8, x0, #3
    adrp x9, _sym_table@PAGE
    add x9, x9, _sym_table@PAGEOFF
    ldr x0, [x9, x8, lsl #3]
    ret

// _env_extend(x0 = env, x1 = sym, x2 = val) -> x0 = new env
.globl _env_extend
_env_extend:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    str x19, [sp, #16]
    mov x19, x0                 // old env
    mov x0, x1                  // sym
    mov x1, x2                  // val
    bl _make_cons               // binding = (sym . val)
    mov x1, x19                 // old env
    bl _make_cons               // (binding . old_env)
    ldr x19, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

// _env_lookup(x0 = env, x1 = sym) -> x0 = val (or ERR_V 0x23 if not found)
.globl _env_lookup
_env_lookup:
    cmp x0, #0x03               // NIL?
    b.eq .Llookup_fail
    ldr x8, [x0, #8]            // binding = car(env)
    ldr x9, [x8, #8]            // key = car(binding)
    cmp x9, x1
    b.eq .Llookup_hit
    ldr x0, [x0, #16]           // env = cdr(env)
    b _env_lookup
.Llookup_hit:
    ldr x0, [x8, #16]           // val = cdr(binding)
    ret
.Llookup_fail:
    mov x0, #0x23               // ERR_V
    ret

// Helper to bind a builtin: _reg_builtin(x0 = name cstr, x1 = id)
_reg_builtin:
    stp x29, x30, [sp, #-32]!
    mov x29, sp
    stp x19, x20, [sp, #16]
    mov x19, x1
    bl _intern_cstr
    mov x20, x0                 // sym
    mov x0, x19
    bl _make_builtin
    mov x2, x0                  // val
    mov x1, x20                 // sym
    adrp x8, _global_env@PAGE
    ldr x0, [x8, _global_env@PAGEOFF]
    bl _env_extend
    adrp x8, _global_env@PAGE
    str x0, [x8, _global_env@PAGEOFF]
    ldp x19, x20, [sp, #16]
    ldp x29, x30, [sp], #32
    ret

_init_builtins:
    stp x29, x30, [sp, #-16]!
    mov x29, sp

    adrp x0, _s_add@PAGE
    add x0, x0, _s_add@PAGEOFF
    mov x1, #0
    bl _reg_builtin
    adrp x0, _s_sub@PAGE
    add x0, x0, _s_sub@PAGEOFF
    mov x1, #1
    bl _reg_builtin
    adrp x0, _s_mul@PAGE
    add x0, x0, _s_mul@PAGEOFF
    mov x1, #2
    bl _reg_builtin
    adrp x0, _s_div@PAGE
    add x0, x0, _s_div@PAGEOFF
    mov x1, #3
    bl _reg_builtin
    adrp x0, _s_mod@PAGE
    add x0, x0, _s_mod@PAGEOFF
    mov x1, #4
    bl _reg_builtin
    adrp x0, _s_eq@PAGE
     add x0, x0, _s_eq@PAGEOFF
     mov x1, #5
    bl _reg_builtin
    adrp x0, _s_lt@PAGE
     add x0, x0, _s_lt@PAGEOFF
     mov x1, #6
    bl _reg_builtin
    adrp x0, _s_gt@PAGE
     add x0, x0, _s_gt@PAGEOFF
     mov x1, #7
    bl _reg_builtin
    adrp x0, _s_le@PAGE
     add x0, x0, _s_le@PAGEOFF
     mov x1, #8
    bl _reg_builtin
    adrp x0, _s_ge@PAGE
     add x0, x0, _s_ge@PAGEOFF
     mov x1, #9
    bl _reg_builtin
    adrp x0, _s_cons@PAGE
    add x0, x0, _s_cons@PAGEOFF
    mov x1, #10
    bl _reg_builtin
    adrp x0, _s_car@PAGE
    add x0, x0, _s_car@PAGEOFF
    mov x1, #11
    bl _reg_builtin
    adrp x0, _s_cdr@PAGE
    add x0, x0, _s_cdr@PAGEOFF
    mov x1, #12
    bl _reg_builtin
    adrp x0, _s_list@PAGE
    add x0, x0, _s_list@PAGEOFF
    mov x1, #13
    bl _reg_builtin
    adrp x0, _s_null@PAGE
    add x0, x0, _s_null@PAGEOFF
    mov x1, #14
    bl _reg_builtin
    adrp x0, _s_pair@PAGE
    add x0, x0, _s_pair@PAGEOFF
    mov x1, #15
    bl _reg_builtin
    adrp x0, _s_nump@PAGE
    add x0, x0, _s_nump@PAGEOFF
    mov x1, #16
    bl _reg_builtin
    adrp x0, _s_not@PAGE
    add x0, x0, _s_not@PAGEOFF
    mov x1, #17
    bl _reg_builtin
    adrp x0, _s_print@PAGE
    add x0, x0, _s_print@PAGEOFF
    mov x1, #18
    bl _reg_builtin

    // Intern special form symbols
    adrp x0, _s_quote@PAGE
     add x0, x0, _s_quote@PAGEOFF
     bl _intern_cstr
    adrp x8, _sym_quote@PAGE
     str x0, [x8, _sym_quote@PAGEOFF]
    adrp x0, _s_define@PAGE
    add x0, x0, _s_define@PAGEOFF
    bl _intern_cstr
    adrp x8, _sym_define@PAGE
    str x0, [x8, _sym_define@PAGEOFF]
    adrp x0, _s_lambda@PAGE
    add x0, x0, _s_lambda@PAGEOFF
    bl _intern_cstr
    adrp x8, _sym_lambda@PAGE
    str x0, [x8, _sym_lambda@PAGEOFF]
    adrp x0, _s_if@PAGE
        add x0, x0, _s_if@PAGEOFF
        bl _intern_cstr
    adrp x8, _sym_if@PAGE
        str x0, [x8, _sym_if@PAGEOFF]
    adrp x0, _s_begin@PAGE
     add x0, x0, _s_begin@PAGEOFF
     bl _intern_cstr
    adrp x8, _sym_begin@PAGE
     str x0, [x8, _sym_begin@PAGEOFF]
    adrp x0, _s_let@PAGE
       add x0, x0, _s_let@PAGEOFF
       bl _intern_cstr
    adrp x8, _sym_let@PAGE
       str x0, [x8, _sym_let@PAGEOFF]

    ldp x29, x30, [sp], #16
    ret

.section __TEXT,__cstring,cstring_literals
_s_add:    .asciz "+"
_s_sub:    .asciz "-"
_s_mul:    .asciz "*"
_s_div:    .asciz "/"
_s_mod:    .asciz "mod"
_s_eq:     .asciz "="
_s_lt:     .asciz "<"
_s_gt:     .asciz ">"
_s_le:     .asciz "<="
_s_ge:     .asciz ">="
_s_cons:   .asciz "cons"
_s_car:    .asciz "car"
_s_cdr:    .asciz "cdr"
_s_list:   .asciz "list"
_s_null:   .asciz "null?"
_s_pair:   .asciz "pair?"
_s_nump:   .asciz "number?"
_s_not:    .asciz "not"
_s_print:  .asciz "println"
_s_quote:  .asciz "quote"
_s_define: .asciz "define"
_s_lambda: .asciz "lambda"
_s_if:     .asciz "if"
_s_begin:  .asciz "begin"
_s_let:    .asciz "let"

.section __DATA,__data
.align 3
.globl _heap_base
_heap_base:     .quad 0
.globl _heap_ptr
_heap_ptr:      .quad 0
.globl _sym_pool
_sym_pool:      .quad 0
.globl _sym_pool_ptr
_sym_pool_ptr:  .quad 0
.globl _sym_count
_sym_count:     .quad 0
.globl _global_env
_global_env:    .quad 0x03

.globl _sym_quote
_sym_quote:     .quad 0
.globl _sym_define
_sym_define:    .quad 0
.globl _sym_lambda
_sym_lambda:    .quad 0
.globl _sym_if
_sym_if:        .quad 0
.globl _sym_begin
_sym_begin:     .quad 0
.globl _sym_let
_sym_let:       .quad 0

.section __DATA,__bss
.align 3
.globl _sym_table
_sym_table:     .space 8192     // 1024 * 8 bytes
