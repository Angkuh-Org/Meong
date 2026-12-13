#ifndef MEONG_CHAT_H
#define MEONG_CHAT_H

#include "app/app.h"

#define SLASH_MAX 16

typedef struct {
    const char *name;
    const char *arg;
    const char *desc;
    const char *label;
    unsigned char label_len;
} SlashCmd;

const SlashCmd *slash_cmds(int *n);
int slash_matches(const App *a, int *idx, int cap);
int slash_open_list(const App *a, int *idx, int cap);
int slash_open_list_at(const App *a, int rows, int cols, int *idx, int cap);
int slash_open(const App *a);
void slash_move(App *a, int dir);
void slash_complete(App *a);
void slash_accept(App *a);
void slash_close(App *a);

void set_model(App *a, const char *id);
void set_effort(App *a, const char *arg);
void set_mode(App *a, const char *arg);
void refresh_models(App *a);
int retry_last(App *a);
void run_command(App *a, const char *cmdline);

/* Tick the foreground shell once; returns 1 while it is still running and
 * the tool chain stays paused at its call. */
int chat_shell_tick(App *a);
/* Ask the foreground shell to stop (TERM, then KILL after the grace tick in
 * chat_shell_tick). The chain settles as cancelled when it exits. */
void chat_shell_cancel(App *a);
int start_generation(App *a);
int finish_generation(App *a, int ok);
int resume_tool_calls(App *a, int allow, int allow_session);
void cancel_tool_chain(App *a);
void cancel_generation(App *a);
void drain_queue(App *a);
void submit_input(App *a);

#endif
