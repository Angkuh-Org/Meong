/*
 * The exec-class handler: one model-supplied command string, run by one fixed
 * shell. No argv array, no action enum, no matcher, no sandbox. Kept out of
 * exec.c so that file stays under the 2,000-line rulebook law.
 */
#include <errno.h>
#include <fcntl.h>
#include <limits.h>
#include <poll.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/resource.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

#include "json/json.h"
#include "tools/perm.h"
#include "tools/shell.h"
#include "tools/tools.h"
#include "util/util.h"

#define SHELL_OUT_CAP (1u << 20)
#define SHELL_POLL_MS 40
#define SHELL_TERM_GRACE_MS 2000
#ifndef SHELL_TIMEOUT_MS
#define SHELL_TIMEOUT_MS 900000
#endif
/* The card has one 512-byte text field and no scroll. Refusing a longer
 * command is the honest alternative to approving unseen tail bytes. */
#define SHELL_CMD_MAX (TOOL_ASK_TEXT_MAX - 1)

/* Absolute path, never PATH resolution: the model's prior is bash and the
 * target's /bin/sh is dash. */
#define SHELL_PATH "/bin/bash"
#define SHELL_ARGV0 "bash"

static ToolPumpFn g_shell_pump;
static void *g_shell_pump_ud;
static volatile sig_atomic_t g_shell_pid;

void tool_set_pump(ToolPumpFn fn, void *ud) {
    g_shell_pump = fn;
    g_shell_pump_ud = ud;
}

/* Signal-handler safe: only kill(2) and a volatile read. */
void tool_kill_active(void) {
    pid_t p = (pid_t)g_shell_pid;
    if (p > 0) {
        kill(-p, SIGKILL);
        kill(p, SIGKILL);
    }
}

static unsigned long long shell_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (unsigned long long)ts.tv_sec * 1000u +
           (unsigned long long)ts.tv_nsec / 1000000u;
}

/*
 * Child output is untrusted display text: drop ESC sequences and the C0
 * controls that can move the cursor (newline, tab and CR survive), and
 * replace an invalid UTF-8 byte with '?'. The JSON copy independently turns
 * any remaining invalid sequence into U+FFFD.
 */
static void shell_sanitize(Buf *b) {
    /* b->p and b->len in locals: a char pointer may alias the Buf struct, so
     * reloading them through b every byte costs two loads in the hot loop. */
    char *p = b->p;
    size_t n = b->len;
    size_t o = 0;
    size_t i = 0;
    while (i < n) {
        unsigned char c = (unsigned char)p[i];
        if (c == 0x1b) {
            i++;
            if (i < n && p[i] == '[') {
                i++;
                while (i < n && !(p[i] >= '@' && p[i] <= '~')) {
                    i++;
                }
                if (i < n) {
                    i++;
                }
            } else if (i < n && p[i] == ']') {
                i++;
                while (i < n) {
                    if (p[i] == '\a') {
                        i++;
                        break;
                    }
                    if (p[i] == 0x1b && i + 1 < n && p[i + 1] == '\\') {
                        i += 2;
                        break;
                    }
                    i++;
                }
            } else if (i < n) {
                i++;
            }
            continue;
        }
        if (c < 0x20 && c != '\n' && c != '\t' && c != '\r') {
            i++;
            continue;
        }
        if (c < 0x80) {
            p[o++] = (char)c;
            i++;
            continue;
        }
        wchar_t wc;
        int k = utf8_next(p + i, n - i, &wc);
        if (k <= 0 || (k == 1 && c >= 0x80 && wc == 0xFFFD)) {
            p[o++] = '?';
            i++;
            continue;
        }
        if (o != i) {
            memmove(p + o, p + i, (size_t)k);
        }
        o += (size_t)k;
        i += (size_t)k;
    }
    b->len = o;
    if (p) {
        p[o] = '\0';
    }
}

/* Non-blocking read into B (up to SHELL_OUT_CAP); keeps draining after the
 * cap so a full pipe cannot stop the child. */
static void shell_read(int fd, Buf *b, int *truncated) {
    char chunk[4096];
    for (;;) {
        ssize_t n = read(fd, chunk, sizeof chunk);
        if (n > 0) {
            size_t room = SHELL_OUT_CAP - b->len;
            size_t take = (size_t)n < room ? (size_t)n : room;
            if (take) {
                buf_add(b, chunk, take);
            }
            if ((size_t)n > take) {
                *truncated = 1;
            }
            continue;
        }
        if (n == 0) {
            return;
        }
        if (errno == EINTR) {
            continue;
        }
        return; /* EAGAIN, or the write end is gone */
    }
}

/*
 * The allow-set is a name list, not a sandbox: a command reads whatever the
 * user can read. MEONG_* is deliberately absent so a shell command is not
 * steered by the parent session's model/route knobs. PATH is the parent's
 * PATH (the target's rustc/npm live outside /usr/local/bin:/usr/bin:/bin);
 * a shell with no locale at all gets C.UTF-8 because the suite's status-line
 * greps use "." against a multibyte spinner and fail in the C locale.
 */
static const char *const SHELL_ENV_NAMES[] = {
    "PATH", "HOME", "TERM", "LANG", "LC_ALL",
    "TMPDIR", "USER", "LOGNAME", "SHELL",
};

static const char *shell_env_value(const char *name) {
    const char *v = getenv(name);
    if (v) {
        return v;
    }
    if (strcmp(name, "PATH") == 0) {
        return "/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin";
    }
    if (strcmp(name, "LANG") == 0 && !getenv("LC_ALL")) {
        return "C.UTF-8";
    }
    return NULL;
}

static void shell_env(Buf *b, char **envp, size_t cap) {
    size_t total = 0;
    size_t n = 0;
    for (size_t i = 0; i < sizeof SHELL_ENV_NAMES / sizeof SHELL_ENV_NAMES[0];
         i++) {
        const char *v = shell_env_value(SHELL_ENV_NAMES[i]);
        if (v) {
            total += strlen(SHELL_ENV_NAMES[i]) + 1 + strlen(v) + 1;
        }
    }
    buf_reserve(b, total);
    for (size_t i = 0; i < sizeof SHELL_ENV_NAMES / sizeof SHELL_ENV_NAMES[0];
         i++) {
        const char *v = shell_env_value(SHELL_ENV_NAMES[i]);
        if (!v || n + 1 >= cap) {
            continue;
        }
        envp[n++] = b->p + b->len;
        buf_adds(b, SHELL_ENV_NAMES[i]);
        buf_addc(b, '=');
        buf_adds(b, v);
        buf_addc(b, '\0');
    }
    envp[n] = NULL;
}

/* One canonical byte string for the ticket. Lengths make the fields
 * unambiguous, so a command cannot collide with the cwd or an env value. */
static void shell_canon(Buf *b, const char *cwd, const char *cmd,
                        size_t clen, const struct stat *sst) {
    struct stat cst;
    int have = stat(cwd, &cst) == 0;
    buf_adds(b, "meong-shell-v1\n");
    buf_adds(b, SHELL_PATH);
    buf_addc(b, '\n');
    buf_printf(b, "%llu:%llu:%llu:%lld:%lld:%o\n",
               (unsigned long long)sst->st_dev,
               (unsigned long long)sst->st_ino,
               (unsigned long long)sst->st_size,
               (long long)sst->st_mtime, (long long)sst->st_mtim.tv_nsec,
               (unsigned)sst->st_mode & 07777u);
    buf_adds(b, cwd);
    buf_addc(b, '\n');
    if (have) {
        buf_printf(b, "%llu:%llu\n", (unsigned long long)cst.st_dev,
                   (unsigned long long)cst.st_ino);
    } else {
        buf_adds(b, "-\n");
    }
    buf_printf(b, "%zu\n", clen);
    buf_add(b, cmd, clen);
    buf_addc(b, '\n');
    for (size_t i = 0; i < sizeof SHELL_ENV_NAMES / sizeof SHELL_ENV_NAMES[0];
         i++) {
        const char *v = shell_env_value(SHELL_ENV_NAMES[i]);
        if (!v) {
            continue;
        }
        buf_printf(b, "%s=%zu:", SHELL_ENV_NAMES[i], strlen(v));
        buf_adds(b, v);
        buf_addc(b, '\n');
    }
}

static void shell_child(const char *cmd, const char *cwd, int devnull,
                        int wfd, pid_t parent, char *const envp[])
    __attribute__((noreturn));

static void shell_child(const char *cmd, const char *cwd, int devnull,
                        int wfd, pid_t parent, char *const envp[]) {
    if (setsid() < 0) {
        _exit(126);
    }
    if (chdir(cwd) != 0) {
        _exit(126);
    }
    if (dup2(devnull, 0) < 0 || dup2(wfd, 1) < 0 || dup2(wfd, 2) < 0) {
        _exit(126);
    }
    long max = sysconf(_SC_OPEN_MAX);
    if (max < 0 || max > 4096) {
        max = 4096;
    }
    for (int fd = 3; fd < (int)max; fd++) {
        close(fd);
    }
    signal(SIGINT, SIG_DFL);
    signal(SIGTERM, SIG_DFL);
    signal(SIGHUP, SIG_DFL);
    signal(SIGPIPE, SIG_DFL);
    sigset_t empty;
    sigemptyset(&empty);
    sigprocmask(SIG_SETMASK, &empty, NULL);
    prctl(PR_SET_PDEATHSIG, SIGKILL, 0, 0, 0);
    if (getppid() != parent) {
        _exit(126);
    }
    if (prctl(PR_SET_NO_NEW_PRIVS, 1, 0, 0, 0) != 0) {
        _exit(126);
    }
    umask(022);
    struct rlimit core = {0, 0};
    setrlimit(RLIMIT_CORE, &core);
    char *argv[] = {SHELL_ARGV0, "--noprofile", "--norc", "-c", (char *)cmd,
                    NULL};
    execve(SHELL_PATH, argv, envp);
    _exit(127);
}

static int shell_fail(char *err, size_t err_cap, const char *msg) {
    if (err && err_cap) {
        snprintf(err, err_cap, "%s", msg);
    }
    return TOOL_ERR;
}

/* The schema has exactly one key. A `timeout_ms`, `cwd`, `env`, `argv`, or
 * any other extra is an error, not a silently ignored field. */
static int shell_keys_ok(const JDoc *d, int root) {
    int n = jkey_count(d, root);
    for (int i = 0; i < n; i++) {
        int k = jkey(d, root, i);
        char *name = k >= 0 ? jstring_alloc(d, k) : NULL;
        int ok = name && strcmp(name, "command") == 0;
        free(name);
        if (!ok) {
            return 0;
        }
    }
    return 1;
}

int tool_prep_shell(const char *cwd, const char *resolved, const JDoc *d,
                    int root, ToolPrep *out, char *err, size_t err_cap) {
    (void)resolved;
    size_t clen = 0;
    char *cmd = tool_arg_string(d, root, "command", "shell", &clen, err,
                                err_cap);
    if (!cmd) {
        return TOOL_ERR;
    }
    if (!shell_keys_ok(d, root)) {
        free(cmd);
        return shell_fail(err, err_cap,
                          "ERROR: shell: unknown argument; only command is "
                          "accepted");
    }
    if (clen == 0) {
        free(cmd);
        return shell_fail(err, err_cap, "ERROR: shell: command is empty");
    }
    if (clen > SHELL_CMD_MAX) {
        free(cmd);
        return shell_fail(err, err_cap,
                          "ERROR: shell: command is longer than 511 bytes; "
                          "write a script and run it");
    }
    for (size_t i = 0; i < clen; i++) {
        unsigned char c = (unsigned char)cmd[i];
        if (c < 0x20 || c == 0x7f) {
            free(cmd);
            return shell_fail(err, err_cap,
                              "ERROR: shell: command must be one printable "
                              "line; use && or write a script");
        }
    }
    struct stat sst;
    if (stat(SHELL_PATH, &sst) != 0 || !S_ISREG(sst.st_mode) ||
        sst.st_uid != 0 || !(sst.st_mode & 0111) ||
        (sst.st_mode & (S_ISUID | S_ISGID))) {
        free(cmd);
        return shell_fail(err, err_cap,
                          "ERROR: shell: /bin/bash is not a trusted "
                          "executable");
    }
    if (perm_protected(cwd)) {
        free(cmd);
        return shell_fail(err, err_cap,
                          "ERROR: shell: refusing a protected working "
                          "directory");
    }
    Buf canon;
    buf_init(&canon);
    shell_canon(&canon, cwd, cmd, clen, &sst);
    out->cmd.hash = meong_siphash24(canon.p, canon.len);
    out->cmd.valid = 1;
    buf_free(&canon);
    memcpy(out->preview, cmd, clen);
    out->preview[clen] = '\0';
    out->preview_len = clen;
    free(cmd);
    return TOOL_OK;
}

int tool_run_shell(const char *cwd, const JDoc *d, int root, void *ud,
                   ToolAuthorizeFn authorize, ToolAsk *ask,
                   const ToolPrep *prep, Buf *out, char *err,
                   size_t err_cap) {
    (void)ud;
    (void)authorize;
    (void)ask;
    if (!prep || !prep->cmd.valid) {
        return shell_fail(err, err_cap, "ERROR: shell: no approved command");
    }
    size_t clen = 0;
    char *cmd = tool_arg_string(d, root, "command", "shell", &clen, err,
                                err_cap);
    if (!cmd) {
        return TOOL_ERR;
    }
    if (clen == 0 || clen > SHELL_CMD_MAX) {
        free(cmd);
        return shell_fail(err, err_cap,
                          "ERROR: shell: command changed after approval");
    }
    int pfd[2] = {-1, -1};
    if (pipe(pfd) != 0) {
        free(cmd);
        return shell_fail(err, err_cap, "ERROR: shell: cannot create a pipe");
    }
    fcntl(pfd[0], F_SETFD, FD_CLOEXEC);
    fcntl(pfd[1], F_SETFD, FD_CLOEXEC);
    int devnull = open("/dev/null", O_RDONLY | O_CLOEXEC);
    if (devnull < 0) {
        close(pfd[0]);
        close(pfd[1]);
        free(cmd);
        return shell_fail(err, err_cap,
                          "ERROR: shell: cannot open /dev/null");
    }
    Buf envbuf;
    buf_init(&envbuf);
    char *envp[12];
    shell_env(&envbuf, envp, sizeof envp / sizeof envp[0]);
    pid_t parent = getpid();
    /* The child shares the uid; dumpable=0 stops it reading the parent's
     * memory and /proc/ppid/environ. It is not a sandbox. */
    int old_dump = prctl(PR_GET_DUMPABLE, 0, 0, 0, 0);
    if (prctl(PR_SET_DUMPABLE, 0, 0, 0, 0) != 0) {
        close(devnull);
        close(pfd[0]);
        close(pfd[1]);
        buf_free(&envbuf);
        free(cmd);
        return shell_fail(err, err_cap,
                          "ERROR: shell: cannot protect the parent process");
    }
    pid_t pid = fork();
    if (pid < 0) {
        if (old_dump >= 0) {
            prctl(PR_SET_DUMPABLE, old_dump, 0, 0, 0);
        }
        close(devnull);
        close(pfd[0]);
        close(pfd[1]);
        buf_free(&envbuf);
        free(cmd);
        return shell_fail(err, err_cap, "ERROR: shell: cannot fork");
    }
    if (pid == 0) {
        close(pfd[0]);
        shell_child(cmd, cwd, devnull, pfd[1], parent, envp);
    }
    /* Publish the pid before any cleanup: a SIGTERM in this window must
     * still reach tool_kill_active(). */
    g_shell_pid = pid;
    close(pfd[1]);
    close(devnull);
    buf_free(&envbuf);
    free(cmd);
    int fl = fcntl(pfd[0], F_GETFL);
    if (fl >= 0) {
        fcntl(pfd[0], F_SETFL, fl | O_NONBLOCK);
    }

    Buf body;
    buf_init(&body);
    int truncated = 0;
    int timedout = 0;
    int cancelled = 0;
    int reaped = 0;
    int status = 0;
    unsigned long long start = shell_ms();
    unsigned long long deadline = start + (unsigned long long)SHELL_TIMEOUT_MS;
    for (;;) {
        siginfo_t si;
        memset(&si, 0, sizeof si);
        if (waitid(P_PID, (id_t)pid, &si, WEXITED | WNOHANG | WNOWAIT) == 0 &&
            si.si_pid == pid) {
            /* Reap the leader only after the rest of its group is gone, so a
             * background grandchild cannot keep the pipe open. */
            kill(-pid, SIGKILL);
            if (waitpid(pid, &status, 0) == pid) {
                reaped = 1;
            }
            break;
        }
        unsigned long long now = shell_ms();
        if (now >= deadline) {
            timedout = 1;
            break;
        }
        unsigned long long left = deadline - now;
        int wait_ms = left < SHELL_POLL_MS ? (int)left : SHELL_POLL_MS;
        struct pollfd p = {.fd = pfd[0], .events = POLLIN};
        int pr = poll(&p, 1, wait_ms);
        if (pr > 0) {
            shell_read(pfd[0], &body, &truncated);
        }
        if (g_shell_pump && g_shell_pump(g_shell_pump_ud)) {
            cancelled = 1;
            break;
        }
    }
    if (!reaped) {
        kill(-pid, SIGTERM);
        kill(pid, SIGTERM);
        unsigned long long until = shell_ms() + SHELL_TERM_GRACE_MS;
        for (;;) {
            int st = 0;
            pid_t w = waitpid(pid, &st, WNOHANG);
            if (w == pid) {
                status = st;
                reaped = 1;
                break;
            }
            if (shell_ms() >= until) {
                break;
            }
            struct pollfd p = {.fd = pfd[0], .events = POLLIN};
            if (poll(&p, 1, 20) > 0) {
                shell_read(pfd[0], &body, &truncated);
            }
        }
        if (!reaped) {
            kill(-pid, SIGKILL);
            kill(pid, SIGKILL);
            if (waitpid(pid, &status, 0) == pid) {
                reaped = 1;
            }
        }
    }
    unsigned long long elapsed = shell_ms() - start;
    g_shell_pid = 0;
    if (old_dump >= 0) {
        prctl(PR_SET_DUMPABLE, old_dump, 0, 0, 0);
    }
    shell_read(pfd[0], &body, &truncated);
    close(pfd[0]);
    if (cancelled) {
        /* The chain must stop; the caller writes the "started, outcome
         * unknown" settlement and settles the calls that never ran. */
        if (err && err_cap) {
            snprintf(err, err_cap,
                     "ERROR: shell: cancelled after it started");
        }
        buf_free(&body);
        return TOOL_CANCELLED;
    }

    size_t raw = body.len;
    shell_sanitize(&body);
    long lines = 0;
    for (size_t i = 0; i < body.len; i++) {
        if (body.p[i] == '\n') {
            lines++;
        }
    }
    if (body.len && body.p[body.len - 1] != '\n') {
        lines++;
    }
    if (timedout) {
        buf_printf(out, "exit: timeout (%d s)\n", SHELL_TIMEOUT_MS / 1000);
    } else if (reaped && WIFEXITED(status)) {
        buf_printf(out, "exit: %d\n", WEXITSTATUS(status));
    } else if (reaped && WIFSIGNALED(status)) {
        buf_printf(out, "exit: signal %d\n", WTERMSIG(status));
    } else {
        buf_adds(out, "exit: unknown\n");
    }
    buf_printf(out, "%llu ms | %zu B | %ld lines%s\n", elapsed, raw, lines,
               truncated ? " | output truncated at 1 MiB" : "");
    buf_add(out, body.p ? body.p : "", body.len);
    buf_free(&body);
    return TOOL_OK;
}
