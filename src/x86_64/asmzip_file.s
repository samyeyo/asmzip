# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

.equ INFO_ISDIR,     56
.equ EO_STRUCT,      0

# O_RDONLY | O_CLOEXEC
.equ O_RDONLY,       0x80000
# O_WRONLY|O_CREAT|O_TRUNC|O_NOFOLLOW|O_CLOEXEC
.equ O_OUT_FLAGS,    0xA0241
.equ AT_FDCWD,       -100

.equ SYS_READ,       0
.equ SYS_WRITE,      1
.equ SYS_CLOSE,      3
.equ SYS_FSTAT,      5
.equ SYS_OPENAT,     257
.equ SYS_UNLINKAT,   263

.equ CHUNK,          65536

.text


# -----| close a file descriptor (rbx holds nothing; preserves callee-saved)
.section .text.close_fd,"ax",@progbits
.type close_fd, @function
close_fd:
    mov eax, SYS_CLOSE
    syscall
    ret
.size close_fd, .-close_fd

.globl asmzip_entry_fread
# -----| extract one entry to a file with Linux syscalls
.section .text.asmzip_entry_fread,"ax",@progbits
.type asmzip_entry_fread, @function
asmzip_entry_fread:
    test rdi, rdi
    jz .Lfr_arg_nopop
    test rdx, rdx
    jz .Lfr_arg_nopop
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 65624
    # reader, path, index
    mov rbx, rdi
    mov r12, rdx
    mov rbp, rsi
    # reject directory entries
    mov rdi, rbx
    mov rsi, rbp
    lea rdx, [rsp + 16]
    call asmzip_reader_entry
    test eax, eax
    jnz .Lfr_ret
    cmp byte ptr [rsp + 16 + INFO_ISDIR], 0
    jne .Lfr_arg
    # open the output file without following symlinks
    mov eax, SYS_OPENAT
    mov rdi, AT_FDCWD
    mov rsi, r12
    mov edx, O_OUT_FLAGS
    mov r10d, 0x1A4
    syscall
    test rax, rax
    js .Lfr_open_fail
    # fd
    mov r13, rax
    mov rdi, rbx
    mov rsi, rbp
    call asmzip_entry_open
    test eax, eax
    jnz .Lfr_cleanup
.Lfr_loop:
    mov rdi, rbx
    lea rsi, [rsp + 80]
    mov edx, CHUNK
    lea rcx, [rsp + 0]
    call asmzip_entry_read
    # status and produced byte count
    mov r15d, eax
    mov r14, qword ptr [rsp + 0]
    test r14, r14
    jz .Lfr_no_write
    xor ebp, ebp
.Lfr_write_loop:
    mov eax, SYS_WRITE
    mov rdi, r13
    lea rsi, [rsp + 80]
    add rsi, rbp
    mov rdx, r14
    sub rdx, rbp
    syscall
    test rax, rax
    js .Lfr_io_fail
    add rbp, rax
    cmp rbp, r14
    jb .Lfr_write_loop
.Lfr_no_write:
    test r15d, r15d
    js .Lfr_err
    cmp r15d, 1
    je .Lfr_done
    test r14, r14
    jz .Lfr_io_fail
    jmp .Lfr_loop
.Lfr_done:
    mov rdi, r13
    call close_fd
    mov rdi, rbx
    call asmzip_entry_close
    test eax, eax
    jnz .Lfr_ret
    xor eax, eax
    jmp .Lfr_ret
.Lfr_io_fail:
    mov r15d, -2
    jmp .Lfr_err
.Lfr_err:
    mov rdi, r13
    call close_fd
    # remove the partial file
    mov eax, SYS_UNLINKAT
    mov rdi, AT_FDCWD
    mov rsi, r12
    xor edx, edx
    syscall
    mov rdi, rbx
    call asmzip_entry_close
    mov eax, r15d
    jmp .Lfr_ret
.Lfr_cleanup:
    mov r15d, eax
    mov rdi, r13
    call close_fd
    mov eax, SYS_UNLINKAT
    mov rdi, AT_FDCWD
    mov rsi, r12
    xor edx, edx
    syscall
    mov eax, r15d
    jmp .Lfr_ret
.Lfr_open_fail:
    cmp rax, -40
    je .Lfr_symlink
    mov eax, -2
    jmp .Lfr_ret
.Lfr_symlink:
    mov eax, -9
    jmp .Lfr_ret
.Lfr_arg:
    mov eax, -1
.Lfr_ret:
    add rsp, 65624
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.Lfr_arg_nopop:
    mov eax, -1
    ret
.size asmzip_entry_fread, .-asmzip_entry_fread



.section .note.GNU-stack,"",@progbits
