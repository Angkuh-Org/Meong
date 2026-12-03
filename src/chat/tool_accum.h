#ifndef MEONG_TOOL_ACCUM_H
#define MEONG_TOOL_ACCUM_H

#include <stddef.h>

#include "tools/tools.h"

typedef struct {
    ToolCall calls[TOOL_MAX_CALLS];
    unsigned char used[TOOL_MAX_CALLS];
    int ncalls;
    int whole;
} ToolAccum;

/* whole=1 replaces a slot (cc); whole=0 appends argument fragments. */
void tool_accum_reset(ToolAccum *ta, int whole);
void tool_accum_clear(ToolAccum *ta);

/*
 * Add one streamed tool_calls[] entry. has_index=0 means the provider omitted
 * the index. A named call without index/id starts a new slot; an argument-only
 * fragment with no index/id continues the last used slot. Two named id-less
 * calls never merge.
 *
 * Return codes separate the causes the old -1 conflated:
 *   0                      accepted
 *   TOOL_ACCUM_ARGS (-1)   arguments exceeded TOOL_MAX_ARGS
 *   TOOL_ACCUM_FULL (-2)   no free slot / index >= TOOL_MAX_CALLS
 *   TOOL_ACCUM_INDEX (-3)  negative index
 * The first keeps the historical -1 so callers that only test non-zero keep
 * working.
 */
enum {
    TOOL_ACCUM_ARGS = -1,
    TOOL_ACCUM_FULL = -2,
    TOOL_ACCUM_INDEX = -3,
};

int tool_accum_add(ToolAccum *ta, int has_index, int index,
                   const char *id, size_t id_len,
                   const char *name, size_t name_len,
                   const char *args, size_t args_len);

#endif
