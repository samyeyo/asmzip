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
        EXTERN CreateDirectoryA:PROC
        EXTERN ReadFile:PROC
        EXTERN WriteFile:PROC
        EXTERN GetFileTime:PROC
        EXTERN GetFileAttributesA:PROC
        EXTERN CloseHandle:PROC
        EXTERN DeleteFileA:PROC
        EXTERN MoveFileExA:PROC
        EXTERN asmzip_reader_entry:PROC
        EXTERN asmzip_entry_open:PROC
        EXTERN asmzip_entry_read:PROC
        EXTERN asmzip_entry_close:PROC
        EXTERN asmzip_entry_begin:PROC
        EXTERN asmzip_entry_write:PROC
        EXTERN asmzip_entry_end:PROC
        EXTERN i_asmzip_path_ok:PROC

INFO_ISDIR EQU 56
EO_STRUCT EQU 0
GENERIC_READ EQU 80000000h
GENERIC_WRITE EQU 40000000h
FILE_SHARE_ALL EQU 7h
CREATE_NEW EQU 1
CREATE_ALWAYS EQU 2
OPEN_EXISTING EQU 3
FILE_ATTRIBUTE_NORMAL EQU 80h
INVALID_FILE_ATTRIBUTES EQU -1
FILE_ATTRIBUTE_DIRECTORY EQU 10h
FILE_ATTRIBUTE_REPARSE_POINT EQU 400h
MOVEFILE_REPLACE_EXISTING EQU 1h
MOVEFILE_WRITE_THROUGH EQU 8h
CHUNK EQU 65536

        ; stack frame offsets (after 8 pushes and sub rsp, 73992)
F_INFO EQU 64
F_PRODUCED EQU 128
F_STATUS EQU 136
F_OFF EQU 140
F_HANDLE EQU 144
F_WRITTEN EQU 152
F_LASTSEP EQU 160
F_TMPCNT EQU 164
F_PATH EQU 192
F_TMP EQU 4288
F_BUF EQU 8384
F_SIZE EQU 73992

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
        ; probe stack pages before allocating the large frame (Windows guard pages)
    mov rax, rsp
    mov r11, rsp
    sub r11, F_SIZE
Lfr_probe:
    sub rax, 4096
    mov byte ptr [rax], 0
    cmp rax, r11
    ja Lfr_probe
    sub rsp, F_SIZE
    test rcx, rcx
    jz Lfr_arg
    test r8, r8
    jz Lfr_arg
    mov rbx, rcx
    mov r12, rdx
    mov rbp, r8
        ; reject directory entries
    mov rcx, rbx
    mov rdx, r12
    lea r8, [rsp + F_INFO]
    call asmzip_reader_entry
    test eax, eax
    jnz Lfr_ret
    cmp byte ptr [rsp + F_INFO + INFO_ISDIR], 0
    jne Lfr_arg
        ; validate the entry before any file-system change
    mov rcx, rbx
    mov rdx, r12
    call asmzip_entry_open
    test eax, eax
    jnz Lfr_ret
        ; copy fs_path to the stack buffer and normalise separators
    xor ecx, ecx
Lfr_copy:
    movzx eax, byte ptr [rbp + rcx]
    test eax, eax
    jz Lfr_copied
    cmp rcx, 4095
    jae Lfr_path_err
    cmp eax, 5ch
    jne Lfr_norm
    mov eax, 2fh
Lfr_norm:
    mov byte ptr [rsp + rcx + F_PATH], al
    inc rcx
    jmp Lfr_copy
Lfr_copied:
    mov byte ptr [rsp + rcx + F_PATH], 0
    test rcx, rcx
    jz Lfr_path_err
    cmp byte ptr [rsp + rcx + F_PATH - 1], 2fh
    je Lfr_path_err
    lea rdi, [rsp + F_PATH]
    mov rsi, rcx
    call i_asmzip_path_ok
    test eax, eax
    jz Lfr_path_err
        ; walk every parent component: no reparse points, must be a directory
    mov dword ptr [rsp + F_LASTSEP], -1
    xor r13d, r13d
Lfr_scan:
    movzx eax, byte ptr [rsp + r13 + F_PATH]
    test eax, eax
    jz Lfr_scan_done
    cmp eax, 2fh
    jne Lfr_scan_next
    mov dword ptr [rsp + F_LASTSEP], r13d
    test r13d, r13d
    jz Lfr_scan_next
    lea rdi, [rsp + F_TMP]
    lea rsi, [rsp + F_PATH]
    mov rcx, r13
    rep movsb
    mov byte ptr [rdi], 0
    lea rcx, [rsp + F_TMP]
    call GetFileAttributesA
    cmp eax, INVALID_FILE_ATTRIBUTES
    jne Lfr_parent_ok
    lea rcx, [rsp + F_TMP]
    xor edx, edx
    call CreateDirectoryA
    lea rcx, [rsp + F_TMP]
    call GetFileAttributesA
    cmp eax, INVALID_FILE_ATTRIBUTES
    je Lfr_io_err_nofd
Lfr_parent_ok:
    test eax, FILE_ATTRIBUTE_REPARSE_POINT
    jnz Lfr_symlink
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jz Lfr_io_err_nofd
Lfr_scan_next:
    inc r13
    jmp Lfr_scan
Lfr_scan_done:
        ; final path: reject an existing reparse point or directory
    lea rcx, [rsp + F_PATH]
    call GetFileAttributesA
    cmp eax, INVALID_FILE_ATTRIBUTES
    je Lfr_final_ok
    test eax, FILE_ATTRIBUTE_REPARSE_POINT
    jnz Lfr_symlink
    test eax, FILE_ATTRIBUTE_DIRECTORY
    jnz Lfr_io_err_nofd
Lfr_final_ok:
        ; build a temporary file name in the same directory
    mov r14d, dword ptr [rsp + F_LASTSEP]
    inc r14d
    lea rdi, [rsp + F_TMP]
    lea rsi, [rsp + F_PATH]
    mov rcx, r14
    rep movsb
    lea rdi, [rsp + F_TMP]
    add rdi, r14
    mov dword ptr [rdi], 6d73612eh
    mov dword ptr [rdi + 4], 5f70697ah
    mov dword ptr [rdi + 8], 5f706d74h
    mov dword ptr [rsp + F_TMPCNT], 30h
Lfr_tmp_try:
    lea rdi, [rsp + F_TMP]
    add rdi, r14
    mov eax, dword ptr [rsp + F_TMPCNT]
    mov byte ptr [rdi + 12], al
    mov byte ptr [rdi + 13], 0
    lea rcx, [rsp + F_TMP]
    mov rdx, GENERIC_WRITE
    xor r8d, r8d
    xor r9d, r9d
    mov qword ptr [rsp + 32], CREATE_NEW
    mov qword ptr [rsp + 40], FILE_ATTRIBUTE_NORMAL
    mov qword ptr [rsp + 48], 0
    call CreateFileA
    cmp rax, -1
    jne Lfr_tmp_ok
    inc dword ptr [rsp + F_TMPCNT]
    cmp dword ptr [rsp + F_TMPCNT], 39h
    jbe Lfr_tmp_try
    mov dword ptr [rsp + F_STATUS], -2
    jmp Lfr_close_no_tmp
Lfr_tmp_ok:
    mov qword ptr [rsp + F_HANDLE], rax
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
    jnz Lfr_close_fail
    lea rcx, [rsp + F_TMP]
    lea rdx, [rsp + F_PATH]
    mov r8d, 9
    call MoveFileExA
    test eax, eax
    jz Lfr_move_fail
    xor eax, eax
    jmp Lfr_ret
Lfr_close_fail:
    mov r15d, eax
    lea rcx, [rsp + F_TMP]
    call DeleteFileA
    mov eax, r15d
    jmp Lfr_ret
Lfr_move_fail:
    lea rcx, [rsp + F_TMP]
    call DeleteFileA
    mov eax, -2
    jmp Lfr_ret
Lfr_io_fail:
    mov dword ptr [rsp + F_STATUS], -2
Lfr_err:
    mov rcx, qword ptr [rsp + F_HANDLE]
    call CloseHandle
    lea rcx, [rsp + F_TMP]
    call DeleteFileA
    mov rcx, rbx
    call asmzip_entry_close
    mov eax, dword ptr [rsp + F_STATUS]
    jmp Lfr_ret
Lfr_path_err:
    mov dword ptr [rsp + F_STATUS], -8
    jmp Lfr_close_no_tmp
Lfr_symlink:
    mov dword ptr [rsp + F_STATUS], -9
    jmp Lfr_close_no_tmp
Lfr_io_err_nofd:
    mov dword ptr [rsp + F_STATUS], -2
Lfr_close_no_tmp:
    mov rcx, rbx
    call asmzip_entry_close
    mov eax, dword ptr [rsp + F_STATUS]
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
