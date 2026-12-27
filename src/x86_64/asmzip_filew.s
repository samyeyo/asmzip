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

.equ CHUNK,          16384

.text

# -----| convert a unix time to MS-DOS time and date
# rdi = seconds; returns eax = dos time, edx = dos date (clamped to 1980..2107)
.type unix_to_dos, @function
unix_to_dos:
    test rdi, rdi
    jns .Lud_pos
    xor edi, edi
.Lud_pos:
    # 2107-12-31 23:59:58 UTC
    mov rax, 4354819198
    cmp rdi, rax
    jbe .Lud_in_range
    mov rdi, rax
.Lud_in_range:
    mov rax, rdi
    xor edx, edx
    mov rcx, 86400
    # rax = days, rdx = seconds in day
    div rcx
    # days from 1970-01-01 to 1980-01-01
    cmp rax, 3652
    jb .Lud_1980
    sub rax, 3652
    # days since 1980-01-01
    mov rsi, rax
    mov rax, rdx
    xor edx, edx
    mov rcx, 3600
    div rcx
    # hour
    mov r8, rax
    mov rax, rdx
    xor edx, edx
    mov rcx, 60
    div rcx
    # minute and second
    mov r9, rax
    mov r10, rdx
    # year
    mov edi, 1980
.Lud_year:
    # leap flag
    xor ecx, ecx
    test edi, 3
    jnz .Lud_no_leap
    cmp edi, 2100
    je .Lud_no_leap
    mov ecx, 1
.Lud_no_leap:
    lea r11d, [rcx + 365]
    cmp rsi, r11
    jb .Lud_year_ok
    sub rsi, r11
    inc edi
    jmp .Lud_year
.Lud_year_ok:
    lea r11, [rip + .Lmonth_len]
    # month index 0..11
    xor edx, edx
.Lud_month:
    movzx eax, byte ptr [r11 + rdx]
    cmp edx, 1
    jne .Lud_not_feb
    add eax, ecx
.Lud_not_feb:
    cmp rsi, rax
    jb .Lud_month_ok
    sub rsi, rax
    inc edx
    jmp .Lud_month
.Lud_month_ok:
    # month 1..12
    inc edx
    mov r11d, edi
    sub r11d, 1980
    shl r11d, 9
    mov eax, edx
    shl eax, 5
    or r11d, eax
    lea eax, [rsi + 1]
    or r11d, eax
    mov eax, r8d
    shl eax, 11
    mov ecx, r9d
    shl ecx, 5
    or eax, ecx
    mov ecx, r10d
    shr ecx, 1
    or eax, ecx
    mov edx, r11d
    ret
.Lud_1980:
    xor eax, eax
    # 1980-01-01
    mov edx, 0x21
    ret
.size unix_to_dos, .-unix_to_dos

# -----| close a file descriptor (rbx holds nothing; preserves callee-saved)
.section .text.close_fd,"ax",@progbits
.type close_fd, @function
close_fd:
    mov eax, SYS_CLOSE
    syscall
    ret
.size close_fd, .-close_fd


.globl asmzip_entry_fwrite
# -----| add a regular file as a new entry with Linux syscalls
.section .text.asmzip_entry_fwrite,"ax",@progbits
.type asmzip_entry_fwrite, @function
asmzip_entry_fwrite:
    test rdi, rdi
    jz .Lfw_arg_nopop
    test rsi, rsi
    jz .Lfw_arg_nopop
    test rdx, rdx
    jz .Lfw_arg_nopop
    push rbx
    push rbp
    push r12
    push r13
    push r14
    push r15
    sub rsp, 16568
    # writer, fs_path, name, name_len, opts
    mov rbx, rdi
    mov rbp, rsi
    mov r12, rdx
    mov r13, rcx
    mov r15, r8
    # open the source file
    mov eax, SYS_OPENAT
    mov rdi, AT_FDCWD
    mov rsi, rbp
    mov edx, O_RDONLY
    xor r10d, r10d
    syscall
    test rax, rax
    js .Lfw_io_fail_nofd
    # fd
    mov r14, rax
    # fstat
    mov eax, SYS_FSTAT
    mov rdi, r14
    lea rsi, [rsp + 24]
    syscall
    test rax, rax
    js .Lfw_io_fail
    mov eax, dword ptr [rsp + 24 + 24]
    and eax, 0xF000
    cmp eax, 0x8000
    jne .Lfw_notreg
    test r15, r15
    jz .Lfw_default_opts
    cmp dword ptr [r15 + EO_STRUCT], 24
    jne .Lfw_badarg
    mov rax, qword ptr [r15 + 0]
    mov qword ptr [rsp + 0], rax
    mov rax, qword ptr [r15 + 8]
    mov qword ptr [rsp + 8], rax
    mov rax, qword ptr [r15 + 16]
    mov qword ptr [rsp + 16], rax
    jmp .Lfw_opts_done
.Lfw_default_opts:
    mov dword ptr [rsp + 0], 24
    mov dword ptr [rsp + 4], 0
    mov word ptr [rsp + 6], 0
    mov rax, qword ptr [rsp + 24 + 88]
    mov rdi, rax
    call unix_to_dos
    mov dword ptr [rsp + 8], eax
    mov dword ptr [rsp + 12], edx
    mov eax, dword ptr [rsp + 24 + 24]
    and eax, 0xFFFF
    shl eax, 16
    mov dword ptr [rsp + 16], eax
    mov dword ptr [rsp + 20], 0
.Lfw_opts_done:
    mov rdi, rbx
    mov rsi, r12
    mov rdx, r13
    lea rcx, [rsp + 0]
    call asmzip_entry_begin
    test eax, eax
    jnz .Lfw_err
.Lfw_loop:
    mov eax, SYS_READ
    mov rdi, r14
    lea rsi, [rsp + 176]
    mov edx, CHUNK
    syscall
    test rax, rax
    js .Lfw_io_fail_entry
    jz .Lfw_eof
    mov rdi, rbx
    lea rsi, [rsp + 176]
    mov rdx, rax
    call asmzip_entry_write
    test eax, eax
    jnz .Lfw_err_entry
    jmp .Lfw_loop
.Lfw_eof:
    mov rdi, rbx
    call asmzip_entry_end
    test eax, eax
    jnz .Lfw_err
    mov rdi, r14
    call close_fd
    xor eax, eax
    jmp .Lfw_ret
.Lfw_io_fail_entry:
    mov r15d, -2
    jmp .Lfw_err_entry_saved
.Lfw_err_entry:
    mov r15d, eax
.Lfw_err_entry_saved:
    mov rdi, rbx
    mov esi, r15d
    call asmzip_writer_fail
    mov eax, r15d
    jmp .Lfw_err
.Lfw_notreg:
    mov eax, -1
    jmp .Lfw_err
.Lfw_badarg:
    mov eax, -1
    jmp .Lfw_err
.Lfw_io_fail:
    mov eax, -2
    jmp .Lfw_err
.Lfw_err:
    mov r15d, eax
    mov rdi, r14
    call close_fd
    mov eax, r15d
    jmp .Lfw_ret
.Lfw_io_fail_nofd:
    mov eax, -2
.Lfw_ret:
    add rsp, 16568
    pop r15
    pop r14
    pop r13
    pop r12
    pop rbp
    pop rbx
    ret
.Lfw_arg_nopop:
    mov eax, -1
    ret
.size asmzip_entry_fwrite, .-asmzip_entry_fwrite

.section .rodata
.Lmonth_len:
    .byte 31,28,31,30,31,30,31,31,30,31,30,31

.section .note.GNU-stack,"",@progbits
