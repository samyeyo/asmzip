; asmzip
; Copyright (c) 2027 Tine Samir
; MIT License

        OPTION CASEMAP:NONE

        EXTERN asmgz_crc32_update:PROC
        EXTERN asmgz_deflate:PROC
        EXTERN asmgz_deflate_init_format:PROC
        EXTERN asmgz_inflate:PROC
        EXTERN asmgz_inflate_init_format:PROC
        EXTERN CreateFileA:PROC
        EXTERN ReadFile:PROC
        EXTERN WriteFile:PROC
        EXTERN GetFileTime:PROC
        EXTERN GetFileAttributesA:PROC
        EXTERN CloseHandle:PROC
        EXTERN DeleteFileA:PROC
        EXTERN asmzip_reader_entry:PROC
        EXTERN asmzip_entry_open:PROC
        EXTERN asmzip_entry_read:PROC
        EXTERN asmzip_entry_close:PROC
        EXTERN asmzip_entry_begin:PROC
        EXTERN asmzip_entry_write:PROC
        EXTERN asmzip_entry_end:PROC

        ; asmzip
        ; Copyright (c) 2027 Tine Samir
        ; MIT License


INFO_ISDIR EQU 56
EO_STRUCT EQU 0
GENERIC_READ EQU 80000000h
GENERIC_WRITE EQU 40000000h
FILE_SHARE_ALL EQU 7h
CREATE_ALWAYS EQU 2
OPEN_EXISTING EQU 3
FILE_ATTRIBUTE_NORMAL EQU 80h
INVALID_FILE_ATTRIBUTES EQU -1
FILE_ATTRIBUTE_DIRECTORY EQU 10h
FILE_ATTRIBUTE_REPARSE_POINT EQU 400h
CHUNK EQU 65536

        ; stack frame offsets (after 8 pushes and sub rsp, 65736)
F_INFO EQU 64
F_PRODUCED EQU 128
F_STATUS EQU 136
F_OFF EQU 140
F_HANDLE EQU 144
F_WRITTEN EQU 152
F_EO EQU 160
F_FT EQU 184
F_BUF EQU 192
F_SIZE EQU 65736

.code

        PUBLIC asmzip_entry_fread
        ; -----| extract one entry to a file with Windows file API
asmzip_entry_fread:
    push rbx
    push rbp
    push rsi
    push rdi
    push r12
    push r13
    push r14
    push r15
    sub rsp, F_SIZE
    test rcx, rcx
    jz Lfr_arg
    test r8, r8
    jz Lfr_arg
    mov rbx, rcx
    mov rbp, r8
    mov r12, rdx
        ; reject directory entries
    mov rcx, rbx
    mov rdx, r12
    lea r8, [rsp + F_INFO]
    call asmzip_reader_entry
    test eax, eax
    jnz Lfr_ret
    cmp byte ptr [rsp + F_INFO + INFO_ISDIR], 0
    jne Lfr_arg
        ; reject existing symlink/reparse point and directory
    mov rcx, rbp
    call GetFileAttributesA
    cmp eax, INVALID_FILE_ATTRIBUTES
    je Lfr_attrs_ok
    test eax, FILE_ATTRIBUTE_REPARSE_POINT
    jnz Lfr_symlink
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jnz Lfr_io_fail_nofd
Lfr_attrs_ok:
    mov qword ptr [rsp + 32], CREATE_ALWAYS
    mov qword ptr [rsp + 40], FILE_ATTRIBUTE_NORMAL
    mov qword ptr [rsp + 48], 0
    mov rcx, rbp
    mov rdx, GENERIC_WRITE
    xor r8d, r8d
    xor r9d, r9d
    call CreateFileA
    cmp rax, -1
    je Lfr_io_fail_nofd
    mov qword ptr [rsp + F_HANDLE], rax
    mov rcx, rbx
    mov rdx, r12
    call asmzip_entry_open
    test eax, eax
    jnz Lfr_cleanup
Lfr_loop:
    mov rcx, rbx
    lea rdx, [rsp + F_BUF]
    mov r8d, CHUNK
    lea r9, [rsp + F_PRODUCED]
    call asmzip_entry_read
    mov dword ptr [rsp + F_STATUS], eax
    mov ecx, dword ptr [rsp + F_PRODUCED]
    test ecx, ecx
    jz Lfr_no_write
    mov dword ptr [rsp + F_OFF], 0
Lfr_write_loop:
    mov qword ptr [rsp + 32], 0
    mov rcx, qword ptr [rsp + F_HANDLE]
    mov r10d, dword ptr [rsp + F_OFF]
    lea rdx, [rsp + r10 + F_BUF]
    mov r8d, dword ptr [rsp + F_PRODUCED]
    sub r8d, dword ptr [rsp + F_OFF]
    lea r9, [rsp + F_WRITTEN]
    call WriteFile
    test eax, eax
    jz Lfr_io_fail
    mov eax, dword ptr [rsp + F_WRITTEN]
    test eax, eax
    jz Lfr_io_fail
    add dword ptr [rsp + F_OFF], eax
    mov eax, dword ptr [rsp + F_OFF]
    cmp eax, dword ptr [rsp + F_PRODUCED]
    jb Lfr_write_loop
Lfr_no_write:
    mov eax, dword ptr [rsp + F_STATUS]
    test eax, eax
    js Lfr_err
    cmp eax, 1
    je Lfr_done
    cmp dword ptr [rsp + F_PRODUCED], 0
    je Lfr_io_fail
    jmp Lfr_loop
Lfr_done:
    mov rcx, qword ptr [rsp + F_HANDLE]
    call CloseHandle
    mov rcx, rbx
    call asmzip_entry_close
    test eax, eax
    jnz Lfr_ret
    xor eax, eax
    jmp Lfr_ret
Lfr_io_fail:
    mov dword ptr [rsp + F_STATUS], -2
Lfr_err:
    mov rcx, qword ptr [rsp + F_HANDLE]
    call CloseHandle
    mov rcx, rbp
    call DeleteFileA
    mov rcx, rbx
    call asmzip_entry_close
    mov eax, dword ptr [rsp + F_STATUS]
    jmp Lfr_ret
Lfr_cleanup:
    mov dword ptr [rsp + F_STATUS], eax
    mov rcx, qword ptr [rsp + F_HANDLE]
    call CloseHandle
    mov rcx, rbp
    call DeleteFileA
    mov eax, dword ptr [rsp + F_STATUS]
    jmp Lfr_ret
Lfr_io_fail_nofd:
    mov eax, -2
    jmp Lfr_ret
Lfr_symlink:
    mov eax, -9
    jmp Lfr_ret
Lfr_arg:
    mov eax, -1
Lfr_ret:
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


        END
