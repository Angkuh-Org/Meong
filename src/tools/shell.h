#ifndef MEONG_TOOLS_SHELL_H
#define MEONG_TOOLS_SHELL_H

#include <stddef.h>

#include "json/json.h"
#include "tools/perm.h"
#include "tools/tools.h"

/* Build the command ticket: one keyed hash over the exact command string,
 * the canonical cwd (path + dev/ino), the fixed shell path and the child
 * environment. Refuses an empty, over-long, NUL-carrying or protected-cwd
 * command before the card opens. */
int tool_prep_shell(const char *cwd, const char *resolved, const JDoc *d,
                    int root, ToolPrep *out, char *err, size_t err_cap);

/* fork/execve one fixed shell with `-c <command>`: fixed cwd, scrubbed env,
 * stdin /dev/null, merged pipe, monotonic deadline, TERM -> 2 s -> KILL to
 * the child's process group. */
int tool_run_shell(const char *cwd, const JDoc *d, int root, void *ud,
                   ToolAuthorizeFn authorize, ToolAsk *ask,
                   const ToolPrep *prep, Buf *out, char *err,
                   size_t err_cap);

#endif
