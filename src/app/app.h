#ifndef MEONG_APP_H
#define MEONG_APP_H

#include <stddef.h>
#include <stdio.h>
#include <wchar.h>

#include "json/json.h"
#include "chat/tool_accum.h"
#include "net/net.h"
#include "tools/tools.h"
#include "util/util.h"

#define APP_NAME "Meong"
#ifndef APP_VERSION
#define APP_VERSION "0.21.2"
#endif
#define DEFAULT_MODEL "cc/deepseek/deepseek-v4.1-flash"

#define MEONG_INPUT_MAX 2048
#define MAX_HISTORY 100
#define MAX_TEXT (4u << 20)
#define CHAT_BUDGET (200u << 10)

/* Cached for the footer; the sentinel means "recompute on next draw". */
#define MODEL_CTX_UNSET (-2)

/* PAIG forwards these verbatim; an empty effort is never sent. */
#define EFFORT_COUNT 6
extern const char *const EFFORT_LEVELS[EFFORT_COUNT];

/* Permission modes shown in the footer: default asks, Read-Only
 * (MEONG_MODE_YOLO) auto-allows outside-cwd reads, RWE also auto-allows
 * mutate, RWEE also auto-allows exec. --no-mutate/--no-exec outrank all. */
enum {
    MEONG_MODE_DEFAULT = 0,
    MEONG_MODE_YOLO = 1,
    MEONG_MODE_RWE = 2,
    MEONG_MODE_RWEE = 3,
};
#define MODE_COUNT 4
extern const char *const MODE_NAMES[MODE_COUNT];

enum {
    ROLE_USER,
    ROLE_ASSISTANT,
    ROLE_NOTE,
    ROLE_TOOL,
};

/* Display state of a ROLE_TOOL row; the wire only ever sees its text. */
enum {
    TOOL_VIEW_OK,
    TOOL_VIEW_ERR,
    TOOL_VIEW_ASK,
    TOOL_VIEW_RUN,
};

/* The retry button replays whichever request produced the error. */
enum {
    ERR_RETRY_CHAT,
    ERR_RETRY_MODELS,
};

/* Why the current stream failed; settlement names the cause, not the wire. */
enum {
    STREAM_CAUSE_NONE,
    STREAM_CAUSE_ARGS,
    STREAM_CAUSE_INDEX,
    STREAM_CAUSE_CALLS, /* TODO(dead): never assigned since #34 moved the
                           call cap to tool_overflow; the mapping arm in
                           finish_generation is dead. */
};

/* ui/md.c owns the streaming markdown state hanging off Msg. */
struct MdState;

typedef struct {
    int role;
    char *text;
    size_t len;
    size_t cap;
    size_t chars;
    char *disp;
    size_t dlen;
    size_t dcap;
    struct MdState *md;
    char *reason;
    size_t rlen;
    size_t rcap;
    int streaming;
    int stopped;
    size_t lay_off;
    size_t lay_para;
    int lay_row;
    int lay_cont;
    int lay_code;
    unsigned char lay_style;
    int lay_valid;
    int lay_text_start;
    int lay_cursor;
    int has_stats;
    int reason_collapsed;
    int reason_user_set;
    long ptok;
    long ctok;
    long cached_tok;
    unsigned char has_cached;
    double elapsed;
    ToolCall *calls;
    int ncalls;
    int calls_cap;
    size_t args_bytes;
    char *call_id;
    char *tool_name;
    char *tool_label; /* name + flat argument summary; never sent */
    int tool_parent;  /* assistant message that owns this call */
    int tool_pos;     /* position in that message's calls[] */
    int tool_state;
    int tool_open;
    double tool_sec;
    long tool_lines;
    size_t tool_bytes;
    /* tool_live moved out of the value array (was a 256 B inline field
     * inflating every Msg from 288 B to 544 B). It is display-only live
     * tail text for the one running shell row; App.tool_live_rows holds
     * one lazily allocated 256 B slot per message index, only for rows
     * that ever showed a live tail. See tool_live_at() in app.h. */
} Msg;

#define TOOL_LIVE_CAP 256

/* ui/view.c owns the layout row definition. */
typedef struct RLine RLine;

/*
 * Capability fields are tri-state: -1 means the gateway did not report the
 * field, 0 and 1 are explicit upstream answers.
 */
typedef struct {
    long long context_window;
    long long max_output_tokens;
    double in_cost;
    double out_cost;
    signed char vision;
    signed char function_calling;
    signed char reasoning;
    signed char prompt_caching;
    signed char estimated;
} ModelCaps;

typedef struct {
    Endpoint ep;
    char *url;
    char *model;
    char *system_prompt;
    const char *effort;
    char *cwd;
    Msg *msgs;
    int nmsg;
    int msgcap;
    /* Bumped on transcript reset; background jobs from an older generation
     * are killed instead of writing into recycled message rows. */
    unsigned long long msg_gen;
    /* Parallel live-tail slots, indexed like msgs[]; a slot is allocated
     * on first use and freed when its row is released. NULL = no tail. */
    char (*tool_live_rows)[TOOL_LIVE_CAP];
    int tool_live_cap;
    char **models;
    ModelCaps *model_caps;
    int nmodels;

    int picker_open;
    int picker_sel;
    int picker_scroll;
    char picker_filter[96];
    int picker_filter_len;
    int *pick_matches;
    int pick_n;
    int effort_open;
    int effort_sel;
    int mode_open;
    int mode_sel;
    int help_open;
    int pet_open;
    int pet_count;
    int initial_picker;
    int cmd_sel;
    int cmd_hide;
    int cmd_y0;
    int cmd_x0;
    int cmd_w;
    int cmd_h;

    Stream *stream;
    Stream *title_stream;
    char title[96];
    int title_tried;
    Buf title_buf;
    JDoc stream_doc;
    Buf stream_buf;
    Buf stream_tool_id;
    Buf stream_tool_name;
    int streaming;
    /* Foreground shell in flight: the tool chain is paused at this call and
     * tui_run() ticks the job each iteration. tool_msg_idx/tool_call_pos
     * locate its result row; shell_msg_idx caches it for the tick. */
    void *shell_job;
    int shell_msg_idx;
    int gen_idx;
    double gen_start;
    double last_anim;
    long gen_ptok;
    long gen_ctok;
    long gen_cached;
    unsigned char gen_has_cached;
    ToolAccum tool_accum;
    int tool_round;
    int tool_msg_idx;
    int tool_call_pos;
    int tool_pending;
    int tool_call_approved;
    int tool_overflow;
    unsigned tool_over_mask;
    int stream_cause;
    int perm_sel;
    int perm_btn_y;
    int perm_btn_x0[3];
    int perm_btn_x1[3];
    ToolAsk perm_ask;
    unsigned base_perms;
    unsigned session_perms;
    int mode; /* MEONG_MODE_*; set_mode() keeps PERM_YOLO_READ in sync */
    int tools_enabled;
    char stream_err[1024];
    int stream_failed;

    char **queued;
    int nqueued;
    int queued_cap;

    int follow;
    int top;
    int new_below;
    int chat_y0;
    int chat_top;
    int chat_end;
    int brand_y;
    int brand_x0;
    int brand_x1;
    int model_y;
    int model_x0;
    int model_x1;
    int effort_y;
    int effort_x0;
    int effort_x1;
    int mode_y;
    int mode_x0;
    int mode_x1;
    int model_open;
    int model_py0;
    int model_py1;
    int model_px0;
    int model_px1;
    int error_open;
    int error_sel;
    int error_action;
    char error_text[2048];
    int error_y0;
    int error_y1;
    int error_x0;
    int error_x1;
    int error_retry_y;
    int error_close_y;
    int last_failed;
    int pet_y0;
    int pet_y1;
    int pet_x0;
    int pet_x1;
    RLine *lines;
    int nlines;
    int linecap;
    int layout_width;
    int layout_from;
    int layout_dirty;
    double last_layout;

    wchar_t input[MEONG_INPUT_MAX];
    size_t ilen;
    size_t icur;
    wchar_t *hist[MAX_HISTORY];
    int nhist;
    int hist_pos;
    wchar_t *draft;

    int quit;
    int dirty;
    int color;
    int unicode;
    int nerd;
    int ascii;
    int mouse;
    int cursor_on;
    int cur_y;
    int cur_x;
    int have_gen_stats;
    long long model_ctx;
    int last_trimmed;
    long last_ptok;
    long last_ctok;
    long last_cached;
    unsigned char last_has_cached;
    double last_elapsed;
    char models_warn[1024];
} App;

/* Live-tail slot for message idx (row must be a valid msgs[] index), or
 * NULL when the row never showed a shell tail. Allocating variant for the
 * tick writer; the const variant never allocates. */
char *tool_live_at(App *a, int idx);
const char *tool_live_peek(const App *a, int idx);

/* A zeroed App carries effort == NULL; readers must go through this. */
static inline const char *effort_str(const App *a) {
    return a->effort ? a->effort : "";
}

/* App.mode is always MEONG_MODE_*; anything else reads as default. */
static inline const char *mode_str(const App *a) {
    return MODE_NAMES[a->mode == MEONG_MODE_YOLO  ? MEONG_MODE_YOLO
                        : a->mode == MEONG_MODE_RWE ? MEONG_MODE_RWE
                        : a->mode == MEONG_MODE_RWEE ? MEONG_MODE_RWEE
                                                      : MEONG_MODE_DEFAULT];
}

void *xcalloc(size_t n, size_t sz);

char *join_path(const char *dir, const char *name);
char *config_dir(void);
char *cache_dir(void);
char *state_file(void);
char *state_load_model(void);
char *state_load_effort(void);
void state_save_state(const char *model, const char *effort);
const char *effort_canon(const char *s);
const char *mode_canon(const char *s);

void msgs_clear(App *a);
void msg_release(Msg *m);
int msg_add(App *a, int role, const char *text);
void msg_set(Msg *m, const char *text);
int msg_append(Msg *m, const char *s, size_t n);
int msg_append_reason(Msg *m, const char *s, size_t n);
void trim_trailing_ws(Msg *m);

void queue_push(App *a, const char *text);
char *queue_pop(App *a);
void queue_clear(App *a);

#endif
