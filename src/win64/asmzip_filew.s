# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

.equ INFO_ISDIR,     56
.equ EO_STRUCT,      0
.equ GENERIC_READ,   0x80000000
.equ GENERIC_WRITE,  0x40000000
.equ FILE_SHARE_ALL, 0x7
.equ CREATE_ALWAYS,  2
.equ OPEN_EXISTING,  3
.equ FILE_ATTRIBUTE_NORMAL, 0x80
.equ INVALID_FILE_ATTRIBUTES, -1
.equ FILE_ATTRIBUTE_DIRECTORY, 0x10
.equ FILE_ATTRIBUTE_REPARSE_POINT, 0x400
.equ CHUNK,          16384

# stack frame offsets (after 8 pushes and sub rsp, 16584)
.equ F_INFO,     64
.equ F_PRODUCED, 128
.equ F_STATUS,   136
.equ F_OFF,      140
.equ F_HANDLE,   144
.equ F_WRITTEN,  152
.equ F_EO,       160
.equ F_FT,       184
.equ F_BUF,      192
.equ F_SIZE,     16584

.text

# -----| convert unix seconds to MS-DOS time and date (Win64-style helper)
# ecx = seconds; returns eax = dos time, edx = dos date
unix_to_dos:
    push rsi
    push rdi
    mov eax, ecx
    test eax, eax
    jns .Lud_pos
    xor eax, eax
.Lud_pos:
    mov ecx, 86400
    xor edx, edx
    div ecx
    cmp eax, 3652
    jb .Lud_1980
    sub eax, 3652
    mov r11d, eax
    mov eax, edx
    xor edx, edx
    mov ecx, 3600
    div ecx
    mov r8d, eax
    mov eax, edx
    xor edx, edx
    mov ecx, 60
    div ecx
    mov r9d, eax
    mov r10d, edx
    mov esi, 1980
.Lud_year:
    xor ecx, ecx
    test esi, 3
    jnz .Lud_no_leap
    cmp esi, 2100
    je .Lud_no_leap
    mov ecx, 1
.Lud_no_leap:
    lea eax, [rcx + 365]
    cmp r11d, eax
    jb .Lud_year_ok
    sub r11d, eax
    inc esi
    jmp .Lud_year
.Lud_year_ok:
    lea rdx, [rip + .Lmonth_len]
    xor edi, edi
.Lud_month:
    movzx eax, byte ptr [rdx + rdi]
    cmp edi, 1
    jne .Lud_not_feb
    add eax, ecx
.Lud_not_feb:
    cmp r11d, eax
    jb .Lud_month_ok
    sub r11d, eax
    inc edi
    jmp .Lud_month
.Lud_month_ok:
    inc edi
    mov eax, esi
    sub eax, 1980
    shl eax, 9
    mov ecx, edi
    shl ecx, 5
    or eax, ecx
    lea ecx, [r11 + 1]
    or eax, ecx
    mov edx, r8d
    shl edx, 11
    mov ecx, r9d
    shl ecx, 5
    or edx, ecx
    mov ecx, r10d
    shr ecx, 1
    or edx, ecx
    mov ecx, eax
    mov eax, edx
    mov edx, ecx
    pop rdi
    pop rsi
    ret
.Lud_1980:
    xor eax, eax
    mov edx, 0x21
    pop rdi
    pop rsi
    ret


.globl asmzip_entry_fwrite
# -----| add a regular file as an entry with Windows file API
asmzip_entry_fwrite:
    mov r10, qword ptr [rsp + 40]
    push rbx
    push rbp
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    # probe stack pages before allocating the large frame (Windows guard pages)
    mov rax, rsp
    mov r11, rsp
    sub r11, F_SIZE
.Lfw_probe:
    sub rax, 4096
    mov byte ptr [rax], 0
    cmp rax, r11
    ja .Lfw_probe
    sub rsp, F_SIZE
    mov r15, r10
    test rcx, rcx
    jz .Lfw_arg
    test rdx, rdx
    jz .Lfw_arg
    test r8, r8
    jz .Lfw_arg
    mov rbx, rcx
    mov rbp, rdx
    mov r12, r8
    mov r13, r9
    mov rcx, rbp
    call GetFileAttributesA
    cmp eax, INVALID_FILE_ATTRIBUTES
    je .Lfw_io_fail_nofd
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jnz .Lfw_notreg_nofd
    mov qword ptr [rsp + 32], OPEN_EXISTING
    mov qword ptr [rsp + 40], FILE_ATTRIBUTE_NORMAL
    mov qword ptr [rsp + 48], 0
    mov rcx, rbp
    mov rdx, GENERIC_READ
    mov r8, FILE_SHARE_ALL
    xor r9d, r9d
    call CreateFileA
    cmp rax, -1
    je .Lfw_io_fail_nofd
    mov qword ptr [rsp + F_HANDLE], rax
    mov rcx, qword ptr [rsp + F_HANDLE]
    xor edx, edx
    xor r8d, r8d
    lea r9, [rsp + F_FT]
    call GetFileTime
    test eax, eax
    jz .Lfw_io_fail
    test r15, r15
    jz .Lfw_default_opts
    cmp dword ptr [r15 + EO_STRUCT], 24
    jne .Lfw_badarg
    mov eax, dword ptr [r15]
    mov dword ptr [rsp + F_EO], eax
    mov eax, dword ptr [r15 + 4]
    mov dword ptr [rsp + F_EO + 4], eax
    mov eax, dword ptr [r15 + 8]
    mov dword ptr [rsp + F_EO + 8], eax
    mov eax, dword ptr [r15 + 12]
    mov dword ptr [rsp + F_EO + 12], eax
    mov eax, dword ptr [r15 + 16]
    mov dword ptr [rsp + F_EO + 16], eax
    mov eax, dword ptr [r15 + 20]
    mov dword ptr [rsp + F_EO + 20], eax
    jmp .Lfw_opts_done
.Lfw_default_opts:
    mov dword ptr [rsp + F_EO], 24
    mov dword ptr [rsp + F_EO + 4], 0
    mov rax, qword ptr [rsp + F_FT]
    mov rcx, 116444736000000000
    sub rax, rcx
    jc .Lfw_time_zero
    mov rcx, 10000000
    xor edx, edx
    div rcx
    mov rcx, 0xFFFFFFFF
    cmp rax, rcx
    jbe .Lfw_time_ready
    mov rax, rcx
    jmp .Lfw_time_ready
.Lfw_time_zero:
    xor eax, eax
.Lfw_time_ready:
    mov ecx, eax
    call unix_to_dos
    mov dword ptr [rsp + F_EO + 8], eax
    mov dword ptr [rsp + F_EO + 12], edx
    mov dword ptr [rsp + F_EO + 16], 0x81A40000
    mov dword ptr [rsp + F_EO + 20], 0
.Lfw_opts_done:
    mov rcx, rbx
    mov rdx, r12
    mov r8, r13
    lea r9, [rsp + F_EO]
    call asmzip_entry_begin
    test eax, eax
    jnz .Lfw_err
.Lfw_loop:
    mov qword ptr [rsp + 32], 0
    mov rcx, qword ptr [rsp + F_HANDLE]
    lea rdx, [rsp + F_BUF]
    mov r8d, CHUNK
    lea r9, [rsp + F_WRITTEN]
    call ReadFile
    test eax, eax
    jz .Lfw_io_fail_entry
    mov eax, dword ptr [rsp + F_WRITTEN]
    test eax, eax
    jz .Lfw_eof
    mov rcx, rbx
    lea rdx, [rsp + F_BUF]
    mov r8d, eax
    call asmzip_entry_write
    test eax, eax
    jnz .Lfw_err_entry
    jmp .Lfw_loop
.Lfw_eof:
    mov rcx, rbx
    call asmzip_entry_end
    test eax, eax
    jnz .Lfw_err
    mov rcx, qword ptr [rsp + F_HANDLE]
    call CloseHandle
    xor eax, eax
    jmp .Lfw_ret
.Lfw_io_fail_entry:
    mov dword ptr [rsp + F_STATUS], -2
    jmp .Lfw_err_entry_saved
.Lfw_err_entry:
    mov dword ptr [rsp + F_STATUS], eax
.Lfw_err_entry_saved:
    mov rcx, rbx
    mov edx, dword ptr [rsp + F_STATUS]
    call asmzip_writer_fail
    mov eax, dword ptr [rsp + F_STATUS]
    jmp .Lfw_err
.Lfw_notreg_nofd:
    mov eax, -1
    jmp .Lfw_ret
.Lfw_badarg:
    mov eax, -1
    jmp .Lfw_err
.Lfw_io_fail:
    mov eax, -2
.Lfw_err:
    mov dword ptr [rsp + F_STATUS], eax
    mov rcx, qword ptr [rsp + F_HANDLE]
    call CloseHandle
    mov eax, dword ptr [rsp + F_STATUS]
    jmp .Lfw_ret
.Lfw_io_fail_nofd:
    mov eax, -2
    jmp .Lfw_ret
.Lfw_arg:
    mov eax, -1
.Lfw_ret:
    add rsp, F_SIZE
    pop r15
    pop r14
    pop r13
    pop r12
    pop rdi
    pop rsi
    pop rbp
    pop rbx
    ret

.section .rdata,"dr"
.Lmonth_len:
    .byte 31,28,31,30,31,30,31,31,30,31,30,31
