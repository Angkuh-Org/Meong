/*
 * The exec-class handler: one model-supplied command string, run by one fixed
 * shell. No argv array, no action enum, no matcher, no sandbox. Kept out of
 * exec.c so that file stays under the 2,000-line rulebook law.
 *
 * Execution is foreground: tool_run_shell() forks and returns, the tool
 * chain pauses at this call, and the TUI loop ticks the job until it
 * settles. The model waits for the final result, but keys, scrolling and
 * the composer stay live, and the tool row shows a live tail. A fast child
 * cannot starve deadline/cancel checks because every tick drains a bounded
 * budget.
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
#define SHELL_STEP_BUDGET (64u << 10)
#define SHELL_TERM_GRACE_MS 2000
#define SHELL_MAX_JOBS SHELL_JOB_SLOTS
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

struct ShellJob {
    pid_t pid;
    int fd;
    Buf body;
    unsigned long long start;
    unsigned long long deadline;
    unsigned long long term_deadline;
    int truncated;
    int timedout;
    int cancelled;
    int reaped;
    int term_sent;
    int status;
    int done;
    /* Rebuild throttle for shell_job_tail. */
    unsigned tail_rebuild_ms;
    size_t tail_at;
    /* Persistent scratch for the tail rebuild: kept across rebuilds so a
     * growing job does not malloc/free a fresh copy up to the capture cap
     * every 200 ms. */
    Buf tail_clean;
    char tail_cache[256];
    char cmd[SHELL_CMD_MAX + 1];
};

/* One foreground slot; the pid word is the only thing a signal handler may
 * touch, so teardown stays kill(2)-only. */
static struct ShellJob g_job;
static volatile sig_atomic_t g_pid;

void tool_kill_active(void) {
    shell_jobs_kill_all();
}

static void shell_job_force_kill(ShellJob *j);
static int shell_fail(char *err, size_t err_cap, const char *msg);

/* Shared cold tail for the validation failures in shell_job_start: free the
 * command copy, report, return NULL. One body instead of a copy per site. */
__attribute__((noinline, cold))
static ShellJob *shell_start_fail(char *err, size_t err_cap, char *cmd,
                                  const char *msg) {
    free(cmd);
    shell_fail(err, err_cap, msg);
    return NULL;
}

void shell_jobs_kill_all(void) {
    pid_t p = (pid_t)g_pid;
    if (p > 0) {
        kill(-p, SIGKILL);
        kill(p, SIGKILL);
    }
}

void shell_jobs_reset(void) {
    /* Kill and reap the child before releasing the slot; SIGKILL alone
     * leaves a zombie behind on /clear and quit. */
    if (g_job.pid > 0) {
        shell_job_force_kill(&g_job);
        shell_job_release(&g_job);
    }
}

/* Outlined: the reciprocal-multiply body was inlined at ~6 call sites
 * (~40 insns of duplication); one call per site is noise next to the
 * clock_gettime it wraps. */
__attribute__((noinline))
static unsigned long long shell_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (unsigned long long)ts.tv_sec * 1000u +
           (unsigned long long)ts.tv_nsec / 1000000u;
}

/*
 * Child output is untrusted display text: drop ESC sequences and the C0
 * controls that can move the cursor (newline, tab and CR survive), and
 * replace an invalid UTF-8 byte with '?'. Sanitizing the whole accumulated
 * body avoids split escape sequences across reads.
 */
/* SWAR: is any lane of w outside the printable run [0x20,0x80)? Exact form:
 * high bit set means a lane >= 0x80; a zero lane in (w & 0xe0e0..) means a
 * lane < 0x20. (The textbook ((w-0x20..)&~w&0x80..) test is NOT exact: a
 * borrow from a lower lane can mask a bad upper lane.) */
static int swar_run_bad(unsigned long w) {
    unsigned long m = w & 0xe0e0e0e0e0e0e0e0ul;
    unsigned long hz = ~m & ((~0ul / 0xff) * 0x7f);
    return (w & 0x8080808080808080ul) != 0 || hz != 0;
}

static void shell_sanitize(Buf *b) {
    /* Pointers, not indices: the read cursor advances by post-increment and
     * the write cursor trail is a plain pointer compare. b->p and b->len are
     * loaded once into locals because a char pointer may alias the Buf. */
    char *p = b->p;
    char *cur = p;
    char *end = p ? p + b->len : NULL;
    char *out = p;
    while (cur < end) {
        /* Run fast path: while the next bytes are all printable ASCII, copy
         * them word-wise (identity memcpy when nothing was dropped yet).
         * The SWAR load may read up to 7 bytes past end, but Buf keeps a
         * NUL slot allocated past len, so the over-read stays inside cap. */
        if (end - cur >= 8) {
            unsigned long w;
            memcpy(&w, cur, 8);
            if (!swar_run_bad(w)) {
                do {
                    memcpy(&w, cur, 8);
                    if (swar_run_bad(w)) {
                        break;
                    }
                    if (out != cur) {
                        memcpy(out, cur, 8);
                    }
                    cur += 8;
                    out += 8;
                } while (end - cur >= 8);
                continue;
            }
        }
        unsigned char c = (unsigned char)*cur++;
        /* Fast path first: ordinary printable ASCII is the overwhelming
         * case, so one range test keeps it. Everything rarer (ESC, C0,
         * multibyte) falls into the slow paths below. */
        if (c >= 0x20 && c < 0x80) {
            *out++ = (char)c;
            continue;
        }
        if (c == 0x1b) {
            if (cur < end && *cur == '[') {
                cur++;
                while (cur < end && !(*cur >= '@' && *cur <= '~')) {
                    cur++;
                }
                if (cur < end) {
                    cur++;
                }
            } else if (cur < end && *cur == ']') {
                cur++;
                while (cur < end) {
                    if (*cur == '\a') {
                        cur++;
                        break;
                    }
                    if (*cur == 0x1b && cur + 1 < end && cur[1] == '\\') {
                        cur += 2;
                        break;
                    }
                    cur++;
                }
            } else if (cur < end) {
                cur++;
            }
            continue;
        }
        if (c < 0x20) {
            if (c == '\n' || c == '\t' || c == '\r') {
                *out++ = (char)c;
            }
            continue;
        }
        /* c >= 0x80: validate one UTF-8 sequence. */
        wchar_t wc;
        int k = utf8_next(cur - 1, (size_t)(end - (cur - 1)), &wc);
        if (k <= 0 || (k == 1 && c >= 0x80 && wc == 0xFFFD)) {
            *out++ = '?';
            continue;
        }
        if (out != cur - 1) {
            /* k is 2..4 here (utf8_next range after the rejects above).
             * Fixed-size copies inline; a variable-k memcpy would be two
             * PLT calls (__memcpy_chk + memcpy) per character. The 3-byte
             * case reads 1 byte past the sequence into the temp register
             * only, never storing it; slack past cur-1 stays in-buffer. */
            switch (k) {
            case 2: {
                unsigned short v;
                memcpy(&v, cur - 1, 2);
                memcpy(out, &v, 2);
                break;
            }
            case 3: {
                unsigned int v;
                memcpy(&v, cur - 1, 3);
                memcpy(out, &v, 3);
                break;
            }
            default: {
                unsigned int v;
                memcpy(&v, cur - 1, 4);
                memcpy(out, &v, 4);
                break;
            }
            }
        }
        out += (size_t)k;
        cur += (size_t)k - 1;
    }
    b->len = p ? (size_t)(out - p) : 0;
    if (p) {
        *out = '\0';
    }
}

/* Non-blocking read with a per-tick byte budget. Draining continues past the
 * capture cap so a full pipe cannot stop the child, but the loop always
 * returns so the caller can check waitid(), deadline and cancellation. */
static void shell_read_budget(int fd, Buf *b, int *truncated, size_t budget) {
    /* Reserve once for the whole step instead of a buf_reserve call per
     * 4 KiB chunk; the loop then reads straight into the guaranteed slack.
     * Zero-copy: reads are clamped to the capture room, so the reserved
     * slack is only ever as large as what can still be captured. */
    size_t room0 = SHELL_OUT_CAP - b->len;
    size_t head = budget < room0 ? budget : room0;
    buf_reserve(b, b->len + head);
    if (!b->p) {
        return;
    }
    while (budget > 0) {
        size_t want = budget < 4096 ? budget : 4096;
        size_t room = SHELL_OUT_CAP - b->len;
        if (want > room) {
            want = room;
        }
        if (want > b->cap - b->len) {
            want = b->cap - b->len;
        }
        if (want == 0) {
            /* Capture full: keep draining so the child never blocks on a
             * full pipe, discarding through a scratch chunk. */
            char scratch[4096];
            ssize_t dn = read(fd, scratch, sizeof scratch < budget
                                                ? sizeof scratch
                                                : budget);
            if (dn > 0) {
                *truncated = 1;
                budget -= (size_t)dn;
                continue;
            }
            if (dn == 0 || errno != EINTR) {
                break;
            }
            continue;
        }
        ssize_t n = read(fd, b->p + b->len, want);
        if (n > 0) {
            b->len += (size_t)n;
            budget -= (size_t)n;
            continue;
        }
        if (n == 0 || errno != EINTR) {
            break; /* EOF, EAGAIN, or the write end is gone */
        }
    }
    if (b->len < b->cap) {
        b->p[b->len] = '\0';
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

/* Outlined cold: the never-returning child body (setsid/execve) otherwise
 * inflates the parent frame (0x1f0) and footprint. Measured: parent
 * 1640->1292 B, frame 0x130, net +84 B total. */
__attribute__((noinline, cold))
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

__attribute__((noinline, cold)) static int shell_fail(char *err, size_t err_cap,
                                                      const char *msg) {
    if (err && err_cap) {
        snprintf(err, err_cap, "%s", msg);
    }
    return TOOL_ERR;
}

/* The schema has exactly one key. A `timeout_ms`, `cwd`, `env`, `argv`, or
 * any other extra is an error, not a silently ignored field. */
static int shell_keys_ok(const JDoc *d, int root, const char *key) {
    int n = jkey_count(d, root);
    for (int i = 0; i < n; i++) {
        int k = jkey(d, root, i);
        char *name = k >= 0 ? jstring_alloc(d, k) : NULL;
        int ok = name && strcmp(name, key) == 0;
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
    const char *bad = NULL;
    if (!shell_keys_ok(d, root, "command")) {
        bad = "ERROR: shell: unknown argument; only command is accepted";
    } else if (clen == 0) {
        bad = "ERROR: shell: command is empty";
    } else if (clen > SHELL_CMD_MAX) {
        bad = "ERROR: shell: command is longer than 511 bytes; "
              "write a script and run it";
    }
    struct stat sst;
    if (!bad) {
        for (size_t i = 0; i < clen; i++) {
            unsigned char c = (unsigned char)cmd[i];
            if (c < 0x20 || c == 0x7f) {
                bad = "ERROR: shell: command must be one printable "
                      "line; use && or write a script";
                break;
            }
        }
    }
    if (!bad &&
        (stat(SHELL_PATH, &sst) != 0 || !S_ISREG(sst.st_mode) ||
         sst.st_uid != 0 || !(sst.st_mode & 0111) ||
         (sst.st_mode & (S_ISUID | S_ISGID)))) {
        bad = "ERROR: shell: /bin/bash is not a trusted executable";
    }
    if (!bad && perm_protected(cwd)) {
        bad = "ERROR: shell: refusing a protected working directory";
    }
    if (bad) {
        free(cmd);
        return shell_fail(err, err_cap, bad);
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

ShellJob *shell_job_start(const char *cwd, const JDoc *d, int root,
                          const ToolPrep *prep, char *err, size_t err_cap) {
    if (!prep || !prep->cmd.valid) {
        shell_fail(err, err_cap, "ERROR: shell: no approved command");
        return NULL;
    }
    size_t clen = 0;
    char *cmd = tool_arg_string(d, root, "command", "shell", &clen, err,
                                err_cap);
    if (!cmd) {
        return NULL;
    }
    if (clen == 0 || clen > SHELL_CMD_MAX || clen != prep->preview_len ||
        memcmp(cmd, prep->preview, clen) != 0) {
        return shell_start_fail(err, err_cap, cmd,
                                "ERROR: shell: command changed after "
                                "approval");
    }
    if (g_job.pid != 0) {
        return shell_start_fail(err, err_cap, cmd,
                                "ERROR: shell: another command is already "
                                "running");
    }
    int pfd[2] = {-1, -1};
    if (pipe(pfd) != 0) {
        return shell_start_fail(err, err_cap, cmd,
                                "ERROR: shell: cannot create a pipe");
    }
    fcntl(pfd[0], F_SETFD, FD_CLOEXEC);
    fcntl(pfd[1], F_SETFD, FD_CLOEXEC);
    int devnull = open("/dev/null", O_RDONLY | O_CLOEXEC);
    if (devnull < 0) {
        close(pfd[0]);
        close(pfd[1]);
        return shell_start_fail(err, err_cap, cmd,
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
        return shell_start_fail(err, err_cap, cmd,
                                "ERROR: shell: cannot protect the "
                                "parent process");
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
        return shell_start_fail(err, err_cap, cmd,
                                "ERROR: shell: cannot fork");
    }
    if (pid == 0) {
        close(pfd[0]);
        shell_child(cmd, cwd, devnull, pfd[1], parent, envp);
    }
    if (old_dump >= 0) {
        prctl(PR_SET_DUMPABLE, old_dump, 0, 0, 0);
    }
    close(pfd[1]);
    close(devnull);
    buf_free(&envbuf);
    free(cmd);
    int fl = fcntl(pfd[0], F_GETFL);
    if (fl >= 0) {
        fcntl(pfd[0], F_SETFL, fl | O_NONBLOCK);
    }

    ShellJob *j = &g_job;
    memset(j, 0, sizeof *j);
    j->pid = pid;
    j->fd = pfd[0];
    buf_init(&j->body);
    j->start = shell_ms();
    j->deadline = j->start + (unsigned long long)SHELL_TIMEOUT_MS;
    memcpy(j->cmd, prep->preview, clen);
    j->cmd[clen] = '\0';
    g_pid = (volatile sig_atomic_t)pid;
    return j;
}

int tool_run_shell(const char *cwd, const JDoc *d, int root, void *ud,
                   ToolAuthorizeFn authorize, ToolAsk *ask,
                   const ToolPrep *prep, Buf *out, char *err,
                   size_t err_cap) {
    (void)authorize;
    (void)ask;
    ShellJob *j = shell_job_start(cwd, d, root, prep, err, err_cap);
    if (!j) {
        return TOOL_ERR;
    }
    /* chat.c passes &a->shell_job as ud: hand the handle back so the tool
     * tick can find the run without a registry lookup. */
    if (ud) {
        *(ShellJob **)ud = j;
    }
    buf_clear(out);
    buf_adds(out, j->cmd);
    return TOOL_OK;
}

static void shell_stop(ShellJob *j, int signo) {
    if (j->pid <= 0 || j->term_sent) {
        return;
    }
    kill(-j->pid, signo);
    kill(j->pid, signo);
    j->term_sent = 1;
    j->term_deadline = shell_ms() + SHELL_TERM_GRACE_MS;
}

void shell_job_cancel(ShellJob *j) {
    if (!j || j->pid <= 0 || j->done) {
        return;
    }
    j->cancelled = 1;
    shell_stop(j, SIGTERM);
}

static void shell_clear_pid(void) {
    g_pid = 0;
}

static void shell_job_force_kill(ShellJob *j) {
    if (!j || j->pid <= 0) {
        return;
    }
    if (!j->done) {
        kill(-j->pid, SIGKILL);
        kill(j->pid, SIGKILL);
        while (waitpid(j->pid, &j->status, 0) < 0 && errno == EINTR) {
        }
        j->reaped = 1;
        j->done = 1;
    }
    shell_clear_pid();
}

int shell_job_done(const ShellJob *j) {
    return !j || j->done;
}

pid_t shell_job_pid(const ShellJob *j) {
    return j ? j->pid : -1;
}

unsigned long long shell_job_bytes(const ShellJob *j) {
    return j ? j->body.len : 0;
}

unsigned long long shell_job_elapsed_ms(const ShellJob *j) {
    return j ? shell_ms() - j->start : 0;
}

ShellJob *shell_job_at(int i) {
    (void)i;
    return &g_job;
}

int shell_jobs_live(void) {
    return g_job.pid > 0 && !g_job.done ? 1 : 0;
}

int shell_job_step(ShellJob *j) {
    if (!j || j->pid <= 0) {
        return 1;
    }
    if (j->done) {
        return 1;
    }
    shell_read_budget(j->fd, &j->body, &j->truncated, SHELL_STEP_BUDGET);

    if (j->term_sent) {
        int st = 0;
        pid_t w = waitpid(j->pid, &st, WNOHANG);
        if (w == j->pid) {
            j->status = st;
            j->reaped = 1;
            j->done = 1;
            shell_clear_pid();
        } else if (shell_ms() >= j->term_deadline) {
            kill(-j->pid, SIGKILL);
            kill(j->pid, SIGKILL);
            while (waitpid(j->pid, &j->status, 0) < 0 && errno == EINTR) {
            }
            j->reaped = 1;
            j->done = 1;
            shell_clear_pid();
        }
        return j->done;
    }

    siginfo_t si;
    memset(&si, 0, sizeof si);
    if (waitid(P_PID, (id_t)j->pid, &si,
               WEXITED | WNOHANG | WNOWAIT) == 0 &&
        si.si_pid == j->pid) {
        /* Reap the leader only after the group is gone, so a background
         * grandchild cannot keep the pipe open. */
        kill(-j->pid, SIGKILL);
        while (waitpid(j->pid, &j->status, 0) < 0 && errno == EINTR) {
        }
        j->reaped = 1;
        j->done = 1;
        shell_clear_pid();
        return 1;
    }
    if (shell_ms() >= j->deadline) {
        j->timedout = 1;
        shell_stop(j, SIGTERM);
    }
    return j->done;
}

size_t shell_job_tail(ShellJob *j, char *buf, size_t cap) {
    if (!buf || cap == 0) {
        return 0;
    }
    buf[0] = '\0';
    if (!j || j->body.len == 0) {
        return 0;
    }
    /* The cached window is rebuilt only when new bytes arrived; a silent job
     * must not pay a full 1 MiB sanitize on every 30 ms frame. A growing job
     * also rebuilds at most every 200 ms: the display tail is a live hint,
     * not a byte-exact stream, and the final tail is taken once done. */
    if (j->tail_at == j->body.len) {
        size_t n = strlen(j->tail_cache);
        if (n >= cap) {
            n = cap - 1;
        }
        memcpy(buf, j->tail_cache, n);
        buf[n] = '\0';
        return n;
    }
    unsigned now_ms = (unsigned)shell_ms();
    /* No growth escape: a producer flooding >=64 KiB per tick used to force
     * a full O(body) rebuild every tick (~30/s). The 200 ms ceiling alone
     * bounds rebuilds to ~5/s; the final tail is still taken once done. */
    if (!j->done && now_ms - j->tail_rebuild_ms < 200u) {
        size_t n = strlen(j->tail_cache);
        if (n >= cap) {
            n = cap - 1;
        }
        memcpy(buf, j->tail_cache, n);
        buf[n] = '\0';
        return n;
    }
    j->tail_rebuild_ms = now_ms;
    Buf *cleanp = &j->tail_clean;
    buf_clear(cleanp);
    buf_add(cleanp, j->body.p, j->body.len);
    shell_sanitize(cleanp);
    Buf clean = *cleanp;
    /* Show the last line, including a trailing newline: begin sits ON the
     * last newline's line start, not after it. memrchr scans backwards, so
     * this stays O(last line) instead of O(body). */
    size_t begin = 0;
    char *last_nl = clean.len ? memrchr(clean.p, '\n', clean.len) : NULL;
    char *prev_nl = NULL;
    if (last_nl == clean.p + clean.len - 1) {
        /* Output ends with '\n': step back one more line. */
        prev_nl = last_nl > clean.p
                      ? memrchr(clean.p, '\n', (size_t)(last_nl - clean.p))
                      : NULL;
        begin = prev_nl ? (size_t)(prev_nl - clean.p) + 1 : 0;
    } else {
        begin = last_nl ? (size_t)(last_nl - clean.p) + 1 : 0;
    }
    size_t len = clean.len - begin;
    if (len > sizeof j->tail_cache - 1) {
        begin = clean.len - (sizeof j->tail_cache - 1);
        len = sizeof j->tail_cache - 1;
    }
    memcpy(j->tail_cache, clean.p + begin, len);
    j->tail_cache[len] = '\0';
    j->tail_at = j->body.len;
    /* tail_clean stays allocated for the next rebuild; freed in release. */
    if (len >= cap) {
        len = cap - 1;
    }
    memcpy(buf, j->tail_cache, len);
    buf[len] = '\0';
    return len;
}

static int shell_job_result(ShellJob *j, Buf *out, char *err, size_t err_cap) {
    if (!j || !j->done) {
        return shell_fail(err, err_cap, "ERROR: shell: job is still running");
    }
    /* Sanitize the owned body in place: the job is released right after,
     * so the old copy-then-sanitize allocated and memcpy'd up to 1 MiB for
     * nothing. raw_len is saved first for the size line below. */
    size_t raw_len = j->body.len;
    shell_sanitize(&j->body);
    Buf *cleanp = &j->body;
    unsigned long long elapsed = shell_ms() - j->start;
    long lines = 0;
    for (size_t i = 0; i < cleanp->len; i++) {
        if (cleanp->p[i] == '\n') {
            lines++;
        }
    }
    if (cleanp->len && cleanp->p[cleanp->len - 1] != '\n') {
        lines++;
    }
    if (j->cancelled) {
        buf_adds(out, "exit: cancelled\n");
    } else if (j->timedout) {
        buf_printf(out, "exit: timeout (%d s)\n", SHELL_TIMEOUT_MS / 1000);
    } else if (j->reaped && WIFEXITED(j->status)) {
        buf_printf(out, "exit: %d\n", WEXITSTATUS(j->status));
    } else if (j->reaped && WIFSIGNALED(j->status)) {
        buf_printf(out, "exit: signal %d\n", WTERMSIG(j->status));
    } else {
        buf_adds(out, "exit: unknown\n");
    }
    buf_printf(out, "%llu ms | %zu B | %ld lines%s\n", elapsed, raw_len,
               lines, j->truncated ? " | output truncated at 1 MiB" : "");
    buf_add(out, cleanp->p ? cleanp->p : "", cleanp->len);
    return TOOL_OK;
}

void shell_job_release(ShellJob *j) {
    if (!j || j->pid <= 0) {
        return;
    }
    shell_clear_pid();
    close(j->fd);
    buf_free(&j->body);
    buf_free(&j->tail_clean);
    memset(j, 0, sizeof *j);
    j->fd = -1;
}

/* Final step of the foreground lifecycle: produce the wire envelope and free
 * the slot. A user cancel is reported as TOOL_CANCELLED so the chain settles
 * the started call exactly like the old pump path did. */
int shell_job_collect(ShellJob *j, Buf *out, char *err, size_t err_cap) {
    if (!j || !j->done) {
        return shell_fail(err, err_cap, "ERROR: shell: job is still running");
    }
    int cancelled = j->cancelled;
    int r = shell_job_result(j, out, err, err_cap);
    shell_job_release(j);
    if (r == TOOL_OK && cancelled) {
        return TOOL_CANCELLED;
    }
    return r;
}
