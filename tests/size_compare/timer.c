/* Run a program N times in a directory and print average milliseconds.
 * usage: timer <reps> <dir> <program> [args...]
 */
#ifndef _WIN32
#define _POSIX_C_SOURCE 200809L
#endif
#include <stdio.h>
#include <stdlib.h>
#include <errno.h>

#ifdef _WIN32
#include <windows.h>
#include <process.h>
#include <direct.h>
#include <io.h>
#include <fcntl.h>
#define OPEN_NULL() _open("NUL", _O_WRONLY)
#define DUP(fd) _dup(fd)
#define DUP2(a, b) _dup2((a), (b))
#define CLOSE(fd) _close(fd)
#else
#include <time.h>
#include <unistd.h>
#include <fcntl.h>
#include <sys/wait.h>
#define OPEN_NULL() open("/dev/null", O_WRONLY)
#define DUP(fd) dup(fd)
#define DUP2(a, b) dup2((a), (b))
#define CLOSE(fd) close(fd)
#endif

static void quiet_start(int *saved_out, int *saved_err) {
    *saved_out = DUP(1);
    *saved_err = DUP(2);
    int nullfd = OPEN_NULL();
    if (nullfd >= 0) {
        DUP2(nullfd, 1);
        DUP2(nullfd, 2);
        CLOSE(nullfd);
    }
}

static void quiet_stop(int saved_out, int saved_err) {
    if (saved_out >= 0) { DUP2(saved_out, 1); CLOSE(saved_out); }
    if (saved_err >= 0) { DUP2(saved_err, 2); CLOSE(saved_err); }
}

#ifndef _WIN32
static int run_once(char **args) {
    pid_t pid = fork();
    if (pid < 0) return -1;
    if (pid == 0) {
        execvp(args[0], args);
        _exit(127);
    }
    int status = 0;
    while (waitpid(pid, &status, 0) < 0) {
        if (errno != EINTR) return -1;
    }
    return (WIFEXITED(status) && WEXITSTATUS(status) == 0) ? 0 : -1;
}
#endif

int main(int argc, char **argv) {
    if (argc < 4) {
        fprintf(stderr, "usage: %s <reps> <dir> <program> [args...]\n", argv[0]);
        return 2;
    }
    int reps = atoi(argv[1]);
    if (reps <= 0) {
        fprintf(stderr, "reps must be positive\n");
        return 2;
    }
    if (chdir(argv[2]) != 0) {
        perror("chdir");
        return 1;
    }
    char **args = &argv[3];
    int saved_out = -1, saved_err = -1;
    quiet_start(&saved_out, &saved_err);

#ifdef _WIN32
    LARGE_INTEGER freq, t0, t1;
    QueryPerformanceFrequency(&freq);
    QueryPerformanceCounter(&t0);
    for (int i = 0; i < reps; i++) {
        int rc = _spawnv(_P_WAIT, args[0], (const char *const *)args);
        if (rc != 0) {
            quiet_stop(saved_out, saved_err);
            fprintf(stderr, "command failed: %ld\n", (long)rc);
            return 1;
        }
    }
    QueryPerformanceCounter(&t1);
    double ms = (double)(t1.QuadPart - t0.QuadPart) * 1000.0 /
                (double)freq.QuadPart / (double)reps;
#else
    struct timespec t0, t1;
    clock_gettime(CLOCK_MONOTONIC, &t0);
    for (int i = 0; i < reps; i++) {
        if (run_once(args) != 0) {
            quiet_stop(saved_out, saved_err);
            fprintf(stderr, "command failed: %s\n", args[0]);
            return 1;
        }
    }
    clock_gettime(CLOCK_MONOTONIC, &t1);
    double ms = ((double)(t1.tv_sec - t0.tv_sec) * 1000.0 +
                 (double)(t1.tv_nsec - t0.tv_nsec) / 1000000.0) /
                (double)reps;
#endif
    quiet_stop(saved_out, saved_err);
    printf("%.2f\n", ms);
    return 0;
}
