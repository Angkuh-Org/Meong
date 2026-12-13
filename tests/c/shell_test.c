/*
 * shell handler lifecycle (foreground): exact card text, command ticket,
 * stale ticket, env scrub, stdin, cwd, pipes/redirects, signal status,
 * output sanitize, start/step/collect, tail while running, single-flight
 * refusal, group kill and explicit cancel.
 *
 * tool_execute takes ud twice in spirit: the authorize callback gets the
 * PermPolicy, while the shell handler stores its job handle in ud. This
 * harness routes the policy through a global so both contracts hold at once.
 */
#include <errno.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <time.h>
#include <unistd.h>

#include "tools/perm.h"
#include "tools/shell.h"
#include "tools/tools.h"
#include "util/util.h"

static int g_checks;
static int g_fail;
static ShellJob *g_job;
/* The policy must outlive call(): tool_execute only consults it during the
 * call, but g_pol is assigned inside call() where the struct lives on that
 * frame. Keep one static policy the harness rewrites per call instead. */
static PermPolicy g_policy;

static void ok(int cond, const char *what) {
    g_checks++;
    if (cond) {
        printf("ok %d - %s\n", g_checks, what);
    } else {
        g_fail++;
        printf("FAIL %d - %s\n", g_checks, what);
    }
}

static unsigned long long now_ms(void) {
    struct timespec ts;
    clock_gettime(CLOCK_MONOTONIC, &ts);
    return (unsigned long long)ts.tv_sec * 1000u +
           (unsigned long long)ts.tv_nsec / 1000000u;
}

static enum PermDecision auth(void *ud, PermReq *r) {
    (void)ud;
    return perm_decide(&g_policy, r);
}

static void json_escape(Buf *b, const char *s) {
    for (const unsigned char *p = (const unsigned char *)s; *p; p++) {
        if (*p == '"' || *p == '\\') {
            buf_addc(b, '\\');
            buf_addc(b, (char)*p);
        } else if (*p == '\n') {
            buf_adds(b, "\\n");
        } else if (*p == '\t') {
            buf_adds(b, "\\t");
        } else if (*p < 0x20) {
            buf_printf(b, "\\u%04x", *p);
        } else {
            buf_addc(b, (char)*p);
        }
    }
}

static int call(const char *cwd, const char *cmd, int approved,
                const CommandIdentity *ticket, unsigned perms, ToolAsk *ask,
                Buf *out, char *err, size_t cap) {
    Buf args;
    buf_init(&args);
    buf_adds(&args, "{\"command\":\"");
    json_escape(&args, cmd);
    buf_adds(&args, "\"}");
    g_policy.cwd = cwd;
    g_policy.perms = perms;
    g_policy.call_approved = approved;
    g_policy.approved = NULL;
    g_policy.approved_cmd = approved ? ticket : NULL;
    /* ud is the PermPolicy for authorize (same pointer tool_execute casts);
     * the started job is read back from the shell slot on success. */
    g_job = NULL;
    int r = tool_execute("shell", args.p, args.len, cwd, &g_policy, auth, ask,
                         out, err, cap);
    if (r == TOOL_OK) {
        g_job = shell_job_at(0);
    }
    buf_free(&args);
    return r;
}

/* Two passes: the card, then the approved replay with the ticket it showed.
 * On success g_job holds the running foreground job; out echoes the command. */
static int start_cmd(const char *cwd, const char *cmd, Buf *out, char *err,
                     size_t cap) {
    ToolAsk ask;
    Buf sink;
    buf_init(&sink);
    int r = call(cwd, cmd, 0, NULL, 0, &ask, &sink, err, cap);
    buf_free(&sink);
    if (r != TOOL_NEED_PERM) {
        return r;
    }
    ok(ask.cmd.valid, "prep produced a command ticket");
    ok(strcmp(ask.text, cmd) == 0 && ask.text_len == strlen(cmd),
       "card text is the exact command");
    CommandIdentity ticket = ask.cmd;
    ToolAsk ask2;
    g_job = NULL;
    return call(cwd, cmd, 1, &ticket, 0, &ask2, out, err, cap);
}

static int drain(ShellJob *j) {
    for (int i = 0; i < 5000 && !shell_job_done(j); i++) {
        shell_job_step(j);
        usleep(1000);
    }
    return shell_job_done(j);
}

/* Start, tick to completion, collect the final envelope. */
static int run_cmd(const char *cwd, const char *cmd, Buf *out, char *err,
                   size_t cap) {
    Buf echo;
    buf_init(&echo);
    int r = start_cmd(cwd, cmd, &echo, err, cap);
    if (r != TOOL_OK || !g_job) {
        buf_free(&echo);
        return r == TOOL_OK ? TOOL_ERR : r;
    }
    if (!drain(g_job)) {
        shell_job_release(g_job);
        g_job = NULL;
        buf_free(&echo);
        return TOOL_ERR;
    }
    r = shell_job_collect(g_job, out, NULL, 0);
    g_job = NULL;
    buf_free(&echo);
    return r;
}

static int has(const Buf *b, const char *s) {
    return b->p && strstr(b->p, s) != NULL;
}

static int body_is(const Buf *b, const char *s) {
    const char *nl = b->p ? strchr(b->p, '\n') : NULL;
    if (!nl) {
        return 0;
    }
    nl = strchr(nl + 1, '\n');
    return nl && strcmp(nl + 1, s) == 0;
}

static long read_pid(const char *path) {
    FILE *f = fopen(path, "r");
    if (!f) {
        return -1;
    }
    long pid = -1;
    if (fscanf(f, "%ld", &pid) != 1) {
        pid = -1;
    }
    fclose(f);
    return pid;
}

int main(void) {
    char cwd[4096];
    if (!getcwd(cwd, sizeof cwd)) {
        return 1;
    }
    char err[1024];
    Buf out;
    buf_init(&out);

    int r = run_cmd(cwd, "printf ok", &out, err, sizeof err);
    ok(r == TOOL_OK && has(&out, "exit: 0") && has(&out, "ok") &&
           has(&out, "| 1 lines"),
       "printf ok runs and reports exit/bytes/lines");

    buf_clear(&out);
    r = run_cmd(cwd, "pwd", &out, err, sizeof err);
    ok(r == TOOL_OK && has(&out, cwd), "pwd runs in the fixed cwd");

    buf_clear(&out);
    r = run_cmd(cwd, "printf 'a'; printf 'b' | tr b B", &out, err, sizeof err);
    ok(r == TOOL_OK && has(&out, "aB"), "semicolon and pipe work");

    unlink("shell_redir.txt");
    buf_clear(&out);
    r = run_cmd(cwd, "printf x > shell_redir.txt && cat shell_redir.txt", &out,
                err, sizeof err);
    ok(r == TOOL_OK && has(&out, "x"), "redirect and && work");
    unlink("shell_redir.txt");

    buf_clear(&out);
    r = run_cmd(cwd, "cd / && pwd", &out, err, sizeof err);
    ok(r == TOOL_OK && has(&out, "exit: 0\n") && strstr(out.p, "\n/\n") != NULL,
       "cd inside the command changes only the child");

    buf_clear(&out);
    r = run_cmd(cwd, "exit 7", &out, err, sizeof err);
    ok(r == TOOL_OK && has(&out, "exit: 7"), "a nonzero exit is reported");

    buf_clear(&out);
    r = run_cmd(cwd, "kill -TERM $$", &out, err, sizeof err);
    ok(r == TOOL_OK && has(&out, "exit: signal 15"),
       "a signalled leader is reported as a signal");

    buf_clear(&out);
    r = run_cmd(cwd, "printf '\\033[31mred\\033[0m\\n'", &out, err, sizeof err);
    ok(r == TOOL_OK && has(&out, "red") && memchr(out.p, 0x1b, out.len) == NULL,
       "ESC sequences are stripped from the result");

    buf_clear(&out);
    r = run_cmd(cwd, "read x; echo rc=$?", &out, err, sizeof err);
    ok(r == TOOL_OK && has(&out, "rc=1"), "stdin is /dev/null (read hits EOF)");

    unlink("shell_bg.pid");
    buf_clear(&out);
    r = run_cmd(cwd, "sleep 30 & echo $! > shell_bg.pid; cat shell_bg.pid", &out,
                err, sizeof err);
    long bg = read_pid("shell_bg.pid");
    usleep(100000);
    ok(r == TOOL_OK && bg > 0 && kill((pid_t)bg, 0) != 0 && errno == ESRCH,
       "leader exit kills a background grandchild in the group");
    unlink("shell_bg.pid");

    /* Cancel: TERM to the group, settle as TOOL_CANCELLED with partial body. */
    unlink("shell_cancel.pid");
    buf_clear(&out);
    Buf echo;
    buf_init(&echo);
    unsigned long long t0 = now_ms();
    r = start_cmd(cwd, "echo line1; echo $$ > shell_cancel.pid; sleep 30",
                  &echo, err, sizeof err);
    for (int i = 0; i < 50 && g_job && !shell_job_done(g_job); i++) {
        shell_job_step(g_job);
        usleep(1000);
    }
    shell_job_cancel(g_job);
    drain(g_job);
    unsigned long long dt = now_ms() - t0;
    int cr = shell_job_collect(g_job, &out, NULL, 0);
    g_job = NULL;
    long cp = read_pid("shell_cancel.pid");
    usleep(100000);
    ok(r == TOOL_OK && cr == TOOL_CANCELLED && has(&out, "exit: cancelled") &&
           has(&out, "line1") && dt < 5000 && cp > 0 &&
           kill((pid_t)cp, 0) != 0 && errno == ESRCH,
       "cancel kills the group, keeps partial output, collects as cancelled");
    buf_free(&echo);
    unlink("shell_cancel.pid");

    /* Tail streams before the child exits; collect carries the whole body. */
    buf_clear(&out);
    buf_init(&echo);
    r = start_cmd(cwd, "printf first; sleep 0.3; printf second", &echo, err,
                  sizeof err);
    char tail[256];
    int saw_first = 0;
    for (int i = 0; i < 100 && g_job && !shell_job_done(g_job); i++) {
        shell_job_step(g_job);
        usleep(1000);
        if (shell_job_tail(g_job, tail, sizeof tail) > 0 &&
            strstr(tail, "first") != NULL) {
            saw_first = 1;
            break;
        }
    }
    ok(r == TOOL_OK && saw_first && g_job && !shell_job_done(g_job),
       "tail shows first bytes while the command still runs");
    drain(g_job);
    buf_clear(&out);
    int tr = shell_job_collect(g_job, &out, NULL, 0);
    g_job = NULL;
    ok(tr == TOOL_OK && has(&out, "firstsecond"),
       "collect returns the whole body with the exit envelope");
    buf_free(&echo);

    /* Single flight: a second start while one runs is refused before fork. */
    buf_init(&echo);
    r = start_cmd(cwd, "sleep 5", &echo, err, sizeof err);
    ok(r == TOOL_OK && g_job != NULL && shell_jobs_live() == 1,
       "one foreground command runs at a time");
    buf_clear(&out);
    Buf echo2;
    buf_init(&echo2);
    int r2 = start_cmd(cwd, "printf overlimit", &echo2, err, sizeof err);
    ok(r2 == TOOL_ERR && strstr(err, "already running") != NULL,
       "a second shell while one runs is refused");
    buf_free(&echo2);
    shell_job_cancel(g_job);
    /* Step until truly done (grace included), then collect to free the slot;
     * a single drain pass can return while TERM grace is still pending. */
    for (int i = 0; i < 5000 && !shell_job_done(g_job); i++) {
        shell_job_step(g_job);
        usleep(1000);
    }
    Buf junk;
    buf_init(&junk);
    shell_job_collect(g_job, &junk, NULL, 0);
    buf_free(&junk);
    g_job = NULL;
    buf_free(&echo);
    /* Sweep: no test may leak a running job into the next case. */
    shell_jobs_reset();
    g_job = NULL;

    buf_clear(&out);
    ToolAsk ask;
    r = call(cwd, "printf no", 0, NULL, PERM_NO_EXEC, &ask, &out, err,
             sizeof err);
    ok(r == TOOL_ERR && strstr(err, "MEONG_NO_EXEC") != NULL,
       "MEONG_NO_EXEC denies before the card");

    buf_clear(&out);
    r = call(cwd, "", 0, NULL, 0, &ask, &out, err, sizeof err);
    ok(r == TOOL_ERR && strstr(err, "empty") != NULL,
       "an empty command is refused");

    char longcmd[600];
    memset(longcmd, 'a', sizeof longcmd - 1);
    longcmd[sizeof longcmd - 1] = '\0';
    buf_clear(&out);
    r = call(cwd, longcmd, 0, NULL, 0, &ask, &out, err, sizeof err);
    ok(r == TOOL_ERR && strstr(err, "longer than 511") != NULL,
       "a command the card cannot show is refused");

    buf_clear(&out);
    r = call(cwd, "printf 'a\nb'", 0, NULL, 0, &ask, &out, err, sizeof err);
    ok(r == TOOL_ERR && strstr(err, "printable") != NULL,
       "a control character in the command is refused");

    Buf sink;
    buf_init(&sink);
    r = call(cwd, "printf stale", 0, NULL, 0, &ask, &sink, err, sizeof err);
    CommandIdentity ticket = ask.cmd;
    CommandIdentity other = {.hash = ticket.hash ^ 1u, .valid = 1};
    buf_clear(&out);
    r = call(cwd, "printf stale", 1, &other, 0, &ask, &out, err, sizeof err);
    ok(r == TOOL_ERR && strstr(err, "changed since approval") != NULL,
       "a changed command ticket is stale");
    buf_clear(&out);
    r = run_cmd(cwd, "printf stale", &out, err, sizeof err);
    ok(r == TOOL_OK && has(&out, "stale"), "the matching ticket replays");
    buf_free(&sink);

    Buf extra;
    buf_init(&extra);
    buf_adds(&extra, "{\"command\":\"printf ok\",\"timeout_ms\":1000}");
    g_policy.cwd = cwd;
    g_policy.perms = 0;
    g_policy.call_approved = 0;
    g_policy.approved = NULL;
    g_policy.approved_cmd = NULL;
    buf_clear(&out);
    r = tool_execute("shell", extra.p, extra.len, cwd, &g_policy, auth, &ask,
                     &out, err, sizeof err);
    ok(r == TOOL_ERR && strstr(err, "unknown argument") != NULL,
       "timeout_ms is rejected, not ignored");
    buf_clear(&extra);
    buf_adds(&extra, "{\"command\":\"printf ok\",\"argv\":[\"id\"]}");
    r = tool_execute("shell", extra.p, extra.len, cwd, &g_policy, auth, &ask,
                     &out, err, sizeof err);
    ok(r == TOOL_ERR && strstr(err, "unknown argument") != NULL,
       "argv is rejected, not ignored");
    buf_free(&extra);

    setenv("MEONG_LEAK", "leak", 1);
    buf_clear(&out);
    r = run_cmd(cwd, "printf '%s' \"$MEONG_LEAK\"", &out, err, sizeof err);
    ok(r == TOOL_OK && body_is(&out, ""), "MEONG_* is scrubbed from the child");
    unsetenv("MEONG_LEAK");

    unsetenv("LANG");
    unsetenv("LC_ALL");
    buf_clear(&out);
    r = run_cmd(cwd, "printf '%s' \"$LANG\"", &out, err, sizeof err);
    ok(r == TOOL_OK && has(&out, "C.UTF-8"),
       "an absent locale gets the C.UTF-8 fallback");

    buf_free(&out);
    if (g_fail) {
        printf("%d/%d shell checks failed\n", g_fail, g_checks);
        return 1;
    }
    printf("shell: all %d checks passed\n", g_checks);
    return 0;
}
