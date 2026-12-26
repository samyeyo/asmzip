# asmzip
# Copyright (c) 2027 Tine Samir
# MIT License

.intel_syntax noprefix

.equ INFO_ISDIR,     56
.equ EO_STRUCT,      0

.equ AT_FDCWD,       -100
.equ SYS_READ,       0
.equ SYS_WRITE,      1
.equ SYS_CLOSE,      3
.equ SYS_OPENAT,     257
.equ SYS_MKDIRAT,    258
.equ SYS_UNLINKAT,   263
.equ SYS_RENAMEAT,   264
.equ SYS_READLINKAT, 267

# O_RDONLY|O_DIRECTORY|O_NOFOLLOW|O_CLOEXEC
.equ O_DIR_FLAGS,    0xB0000
# O_WRONLY|O_CREAT|O_EXCL|O_NOFOLLOW|O_CLOEXEC
.equ O_TMP_FLAGS,    0xA00C1

.equ CHUNK,          65536

# stack frame layout
.equ F_INFO,         0
.equ F_PROD,         64
.equ F_TMP,          80
.equ F_FS,           112
.equ F_STATUS,       120
.equ F_PATH,         144
.equ F_BUF,          4240
.equ F_SIZE,         69784

.text

.globl asmzip_entry_fread
# -----| extract one entry to a file with Linux syscalls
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
    sub rsp, F_SIZE
    mov rbx, rdi
    mov rbp, rsi
    mov qword ptr [rsp + F_FS], rdx
    # reject directory entries
    mov rdi, rbx
    mov rsi, rbp
    lea rdx, [rsp + F_INFO]
    call asmzip_reader_entry
    test eax, eax
    jnz .Lfr_ret
    cmp byte ptr [rsp + F_INFO + INFO_ISDIR], 0
    jne .Lfr_arg
    # validate the entry before any file-system change
    mov rdi, rbx
    mov rsi, rbp
    call asmzip_entry_open
    test eax, eax
    jnz .Lfr_ret
    # copy fs_path to the stack buffer
    mov rsi, qword ptr [rsp + F_FS]
    lea rdi, [rsp + F_PATH]
    xor ecx, ecx
.Lfr_copy:
    movzx eax, byte ptr [rsi + rcx]
    test eax, eax
    jz .Lfr_copied
    cmp rcx, 4095
    jae .Lfr_path_err
    mov byte ptr [rdi + rcx], al
    inc rcx
    jmp .Lfr_copy
.Lfr_copied:
    mov byte ptr [rdi + rcx], 0
    # absolute or relative path
    cmp byte ptr [rdi], '/'
    jne .Lfr_rel
    cmp rcx, 1
    jbe .Lfr_path_err
    inc rdi
    lea rsi, [rcx - 1]
    call asmzip_path_ok
    test eax, eax
    jz .Lfr_path_err
    mov byte ptr [rsp + F_TMP], '/'
    mov byte ptr [rsp + F_TMP + 1], 0
    mov eax, SYS_OPENAT
    mov rdi, AT_FDCWD
    lea rsi, [rsp + F_TMP]
    mov edx, O_DIR_FLAGS
    xor r10d, r10d
    syscall
    test rax, rax
    js .Lfr_dir_fail_nodir
    mov r12, rax
    mov r14d, 1
    lea rbp, [rsp + F_PATH + 1]
    jmp .Lfr_split
.Lfr_rel:
    mov rsi, rcx
    call asmzip_path_ok
    test eax, eax
    jz .Lfr_path_err
    mov r12, AT_FDCWD
    xor r14d, r14d
    lea rbp, [rsp + F_PATH]
.Lfr_split:
    mov rsi, rbp
.Lfr_find:
    movzx eax, byte ptr [rsi]
    test eax, eax
    jz .Lfr_last
    cmp eax, '/'
    je .Lfr_sep
    inc rsi
    jmp .Lfr_find
.Lfr_sep:
    mov rdi, rbp
    lea rbp, [rsi + 1]
    mov byte ptr [rsi], 0
    mov rsi, rdi
    mov rdi, r12
    mov edx, O_DIR_FLAGS
    mov eax, SYS_OPENAT
    xor r10d, r10d
    syscall
    test rax, rax
    jns .Lfr_dir_ok
    mov eax, SYS_MKDIRAT
    mov edx, 0x1ED
    syscall
    mov eax, SYS_OPENAT
    mov edx, O_DIR_FLAGS
    xor r10d, r10d
    syscall
    test rax, rax
    js .Lfr_dir_fail
.Lfr_dir_ok:
    mov r13, rax
    test r14d, r14d
    jz .Lfr_no_old_dir
    mov rdi, r12
    mov eax, SYS_CLOSE
    syscall
.Lfr_no_old_dir:
    mov r12, r13
    mov r14d, 1
    jmp .Lfr_split
.Lfr_last:
    mov r15, rbp
    # reject a symlink at the final name
    mov eax, SYS_READLINKAT
    mov rdi, r12
    mov rsi, r15
    lea rdx, [rsp + F_TMP]
    mov r10d, 1
    syscall
    test rax, rax
    jns .Lfr_final_symlink
    # create a temporary file in the same directory
    movabs rax, 0x5f70697a6d73612e
    mov qword ptr [rsp + F_TMP], rax
    mov dword ptr [rsp + F_TMP + 8], 0x5f706d74
    mov r13d, 0x30
.Lfr_tmp_try:
    mov byte ptr [rsp + F_TMP + 12], r13b
    mov byte ptr [rsp + F_TMP + 13], 0
    mov eax, SYS_OPENAT
    mov rdi, r12
    lea rsi, [rsp + F_TMP]
    mov edx, O_TMP_FLAGS
    mov r10d, 0x1A4
    syscall
    test rax, rax
    jns .Lfr_tmp_ok
    cmp rax, -17
    jne .Lfr_tmp_fail
    inc r13d
    cmp r13d, 0x3A
    jb .Lfr_tmp_try
    jmp .Lfr_tmp_fail
.Lfr_tmp_ok:
    mov r13, rax
.Lfr_loop:
    mov rdi, rbx
    lea rsi, [rsp + F_BUF]
    mov edx, CHUNK
    lea rcx, [rsp + F_PROD]
    call asmzip_entry_read
    mov dword ptr [rsp + F_STATUS], eax
    mov rcx, qword ptr [rsp + F_PROD]
    test rcx, rcx
    jz .Lfr_no_write
    xor ebp, ebp
.Lfr_write_loop:
    mov eax, SYS_WRITE
    mov rdi, r13
    lea rsi, [rsp + F_BUF]
    add rsi, rbp
    mov rdx, qword ptr [rsp + F_PROD]
    sub rdx, rbp
    syscall
    test rax, rax
    js .Lfr_io_fail
    add rbp, rax
    cmp rbp, qword ptr [rsp + F_PROD]
    jb .Lfr_write_loop
.Lfr_no_write:
    mov eax, dword ptr [rsp + F_STATUS]
    test eax, eax
    js .Lfr_read_err
    cmp eax, 1
    je .Lfr_done
    cmp qword ptr [rsp + F_PROD], 0
    je .Lfr_io_fail
    jmp .Lfr_loop
.Lfr_done:
    mov rdi, r13
    mov eax, SYS_CLOSE
    syscall
    mov eax, SYS_RENAMEAT
    mov rdi, r12
    lea rsi, [rsp + F_TMP]
    mov rdx, r12
    mov r10, r15
    syscall
    test rax, rax
    js .Lfr_rename_fail
    mov dword ptr [rsp + F_STATUS], 0
    jmp .Lfr_close_dir_entry
.Lfr_rename_fail:
    mov eax, SYS_UNLINKAT
    mov rdi, r12
    lea rsi, [rsp + F_TMP]
    xor edx, edx
    syscall
    mov dword ptr [rsp + F_STATUS], -2
    jmp .Lfr_close_dir_entry
.Lfr_io_fail:
    mov dword ptr [rsp + F_STATUS], -2
.Lfr_read_err:
    mov rdi, r13
    mov eax, SYS_CLOSE
    syscall
    mov eax, SYS_UNLINKAT
    mov rdi, r12
    lea rsi, [rsp + F_TMP]
    xor edx, edx
    syscall
    jmp .Lfr_close_dir_entry
.Lfr_tmp_fail:
    mov dword ptr [rsp + F_STATUS], -2
    jmp .Lfr_close_dir_entry
.Lfr_final_symlink:
    mov dword ptr [rsp + F_STATUS], -9
    jmp .Lfr_close_dir_entry
.Lfr_dir_fail_nodir:
    mov dword ptr [rsp + F_STATUS], -2
    jmp .Lfr_close_entry
.Lfr_dir_fail:
    # the open failed: check whether the failed component is a symlink
    mov eax, SYS_READLINKAT
    mov rdi, r12
    lea rdx, [rsp + F_TMP]
    mov r10d, 1
    syscall
    test rax, rax
    jns .Lfr_dir_sym
    mov dword ptr [rsp + F_STATUS], -2
    jmp .Lfr_close_dir_entry
.Lfr_dir_sym:
    mov dword ptr [rsp + F_STATUS], -9
    jmp .Lfr_close_dir_entry
.Lfr_path_err:
    mov dword ptr [rsp + F_STATUS], -8
    jmp .Lfr_close_entry
.Lfr_close_dir_entry:
    test r14d, r14d
    jz .Lfr_close_entry
    mov rdi, r12
    mov eax, SYS_CLOSE
    syscall
.Lfr_close_entry:
    mov rdi, rbx
    call asmzip_entry_close
    mov eax, dword ptr [rsp + F_STATUS]
    jmp .Lfr_ret
.Lfr_arg:
    mov eax, -1
.Lfr_ret:
    add rsp, F_SIZE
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
