#ifndef MEONG_TOOLS_H
#define MEONG_TOOLS_H

#include <stddef.h>

#include "json/json.h"
#include "tools/perm.h"
#include "util/util.h"

#define TOOL_MAX_CALLS 8
#define TOOL_MAX_ARGS (64u << 10)
#define TOOL_INLINE_MAX (16u << 10)

typedef struct {
    char *id;
    char *name;
    char *args;
    size_t args_len;
    size_t args_cap;
} ToolCall;

enum {
    TOOL_ERR = -1,
    TOOL_OK = 0,
    TOOL_NEED_PERM = 1,
    /* The handler started and the user cancelled it. The chain must stop;
     * the caller settles this call as "started, outcome unknown". */
    TOOL_CANCELLED = 2,
};

/*
 * Decide one operation request. The callback fills req->resolved and returns
 * a PermDecision; PERM_ASK is copied into the caller's ToolAsk. The callback
 * never owns the record.
 */
typedef enum PermDecision (*ToolAuthorizeFn)(void *ud, PermReq *req);

/*
 * Optional TUI pump for a live exec. Called from the handler's poll loop
 * about every 40 ms; returns non-zero to cancel the run. Attached only for
 * the tool that needs it, so read/edit/write pay nothing.
 */
typedef int (*ToolPumpFn)(void *ud);
void tool_set_pump(ToolPumpFn fn, void *ud);

/* Best-effort SIGKILL of the live child group; signal-handler safe. */
void tool_kill_active(void);

/*
 * Build the preview and the content identity before the human is asked. The
 * layer has already filled out->dfd/base/resolved from the dirfd walk, and has
 * already denied a protected path; prep must not authorize or write. On error
 * the call returns TOOL_ERR and no card opens.
 */
typedef int (*ToolPrepFn)(const char *cwd, const char *resolved,
                          const JDoc *d, int root, ToolPrep *out,
                          char *err, size_t err_cap);

/* The static, byte-stable OpenAI tools array. */
const char *tools_json(void);

/*
 * Decode one required string argument, reject an embedded NUL, and prefix the
 * error with the tool name. The caller owns the returned bytes.
 */
char *tool_arg_string(const JDoc *d, int root, const char *key,
                      const char *tool, size_t *len, char *err,
                      size_t err_cap);

/* Short display path: relative inside cwd, ~ under HOME, else absolute. */
void tool_short_path(const char *path, const char *cwd, char *out,
                     size_t cap);

/*
 * Execute one tool call. The class comes from the registration table, not
 * from the caller. On TOOL_NEED_PERM, ask receives the operation record and
 * nothing is executed. On TOOL_ERR, err receives a model-facing message.
 * cwd is the canonical working directory; a mutation never executes without
 * a prepare callback and a matching identity.
 */
int tool_execute(const char *name, const char *args, size_t args_len,
                 const char *cwd, void *ud, ToolAuthorizeFn authorize,
                 ToolAsk *ask, Buf *out, char *err, size_t err_cap);

/*
 * Bound a result for the transcript: inline head/tail plus a notice counted
 * inside TOOL_INLINE_MAX. When the text exceeds the cap, the full text is
 * written under spill_dir as a content-hashed 0600 file; a failed spill keeps
 * the preview and says the full output is unavailable without naming a path.
 */
int tool_bound_result(const char *call_id, const char *text, size_t len,
                      const char *spill_dir, Buf *out,
                      char *err, size_t err_cap);

void tool_call_free(ToolCall *call);

/*
 * Compact, human-facing argument summary for one call, e.g.
 * "src/ui/view.c:170-190" or "\"ROLE_TOOL\"  src/".  The caller prepends the
 * tool name.  This is display-only; the wire keeps the raw JSON arguments.
 */
void tool_call_summary(const char *name, const char *args, size_t args_len,
                       const char *cwd, char *out, size_t cap);

#endif
