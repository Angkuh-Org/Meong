#ifndef MEONG_TOOLS_SHELL_H
#define MEONG_TOOLS_SHELL_H

#include <stddef.h>

#include "json/json.h"
#include "tools/perm.h"
#include "tools/tools.h"

/* At most one foreground shell runs at a time; the tool chain pauses at the
 * call until it settles. The slot count is kept for the signal-safe pid
 * array and the kill-all teardown. */
#define SHELL_JOB_SLOTS 1

/* Build the command ticket: one keyed hash over the exact command string,
 * the canonical cwd (path + dev/ino), the fixed shell path and the child
 * environment. Refuses an empty, over-long, NUL-carrying or protected-cwd
 * command before the card opens. */
int tool_prep_shell(const char *cwd, const char *resolved, const JDoc *d,
                    int root, ToolPrep *out, char *err, size_t err_cap);

/* Start a foreground command and return immediately with the job handle in
 * *job_out. The caller (chat.c) ticks it from the TUI loop and collects the
 * final envelope via shell_job_collect() once shell_job_step() reports done.
 * If ud points at a ShellJob **, the started job is stored there; chat.c
 * passes its active-shell slot so the tick can reach it without a registry
 * lookup. */
int tool_run_shell(const char *cwd, const JDoc *d, int root, void *ud,
                   ToolAuthorizeFn authorize, ToolAsk *ask,
                   const ToolPrep *prep, Buf *out, char *err,
                   size_t err_cap);

/* Opaque foreground run. The job owns the child, its pipe and its captured
 * bytes; chat.c owns the transcript row. */
typedef struct ShellJob ShellJob;

/* Start a child directly, after the approval gate has already passed. */
ShellJob *shell_job_start(const char *cwd, const JDoc *d, int root,
                          const ToolPrep *prep, char *err, size_t err_cap);

/* One non-blocking unit of work: bounded pipe drain, waitid, timeout.
 * Returns 1 once the job reached a terminal state. */
int shell_job_step(ShellJob *j);
int shell_job_done(const ShellJob *j);
pid_t shell_job_pid(const ShellJob *j);
unsigned long long shell_job_bytes(const ShellJob *j);
unsigned long long shell_job_elapsed_ms(const ShellJob *j);

/* Display-only sanitized last line, written into buf. Never sent on the wire;
 * the full body travels only in the collected tool result. */
size_t shell_job_tail(ShellJob *j, char *buf, size_t cap);

/* Collect the final envelope (exit line + ms/bytes/lines + sanitized body)
 * into out and release the job. Returns TOOL_CANCELLED when the user
 * cancelled; the caller settles the started call accordingly. */
int shell_job_collect(ShellJob *j, Buf *out, char *err, size_t err_cap);

void shell_job_cancel(ShellJob *j);
void shell_job_release(ShellJob *j);
ShellJob *shell_job_at(int i);
int shell_jobs_live(void);

/* Kill the foreground child group from a signal handler / teardown: only
 * kill(2) and volatile reads. Reset additionally reaps and frees. */
void shell_jobs_kill_all(void);
void shell_jobs_reset(void);

#endif
