#include "chat/chat.h"

#include <stdarg.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <wchar.h>

#include "api/api.h"
#include "chat/title.h"
#include "tools/shell.h"
#include "ui/ui.h"

static void note(App *a, const char *fmt, ...) {
    char buf[1024];
    va_list ap;
    va_start(ap, fmt);
    vsnprintf(buf, sizeof buf, fmt, ap);
    va_end(ap);
    msg_add(a, ROLE_NOTE, buf);
}

static int has_request_history(const App *a) {
    for (int i = 0; i < a->nmsg; i++) {
        if (a->msgs[i].role == ROLE_USER ||
            a->msgs[i].role == ROLE_ASSISTANT ||
            a->msgs[i].role == ROLE_TOOL) {
            return 1;
        }
    }
    return 0;
}

void set_model(App *a, const char *id) {
    char *trimmed = xstrdup(id);
    char *v = trim_ws(trimmed);
    if (!*v) {
        free(trimmed);
        return;
    }
    int changed = !a->model || strcmp(a->model, v) != 0;
    free(a->model);
    a->model = xstrdup(v);
    state_save_state(a->model, a->effort);
    if (changed) {
        a->have_gen_stats = 0;
        a->model_ctx = MODEL_CTX_UNSET;
        a->last_trimmed = 0;
        a->last_ptok = 0;
        a->last_ctok = 0;
    }
    note(a, "model %s", a->model);
    free(trimmed);
    a->dirty = 1;
}

void set_mode(App *a, const char *arg) {
    if (!arg || !*arg) {
        note(a, "mode %s (default Read-Only RWE RWEE)", mode_str(a));
        return;
    }
    const char *canon = mode_canon(arg);
    if (!canon) {
        note(a, "mode must be default, Read-Only, RWE, or RWEE");
        return;
    }
    /* mode_canon returns a MODE_NAMES pointer by construction (the picker
     * passes MODE_NAMES[sel] directly), so identify by address, not by
     * three more strcmp calls. */
    a->mode = canon == MODE_NAMES[MEONG_MODE_YOLO]
                  ? MEONG_MODE_YOLO
                  : canon == MODE_NAMES[MEONG_MODE_RWE]
                        ? MEONG_MODE_RWE
                        : canon == MODE_NAMES[MEONG_MODE_RWEE]
                              ? MEONG_MODE_RWEE
                              : MEONG_MODE_DEFAULT;
    /* An explicit mode change is the whole read+mutate+exec grant: drop
     * the session bits and the mode-owned base bits so the footer label
     * never lies about the grant. The mutate grant rides
     * PERM_SESSION_MUTATE, so --allow-writes and --no-mutate keep
     * outranking it; the exec grant rides PERM_ALLOW_EXEC, which
     * --no-exec outranks inside perm_decide. */
    a->session_perms &= ~(unsigned)(PERM_SESSION_READ | PERM_SESSION_MUTATE);
    a->base_perms &= ~(unsigned)(PERM_YOLO_READ | PERM_ALLOW_EXEC);
    if (a->mode != MEONG_MODE_DEFAULT) {
        a->base_perms |= PERM_YOLO_READ;
    }
    if (a->mode == MEONG_MODE_RWE || a->mode == MEONG_MODE_RWEE) {
        a->session_perms |= PERM_SESSION_MUTATE;
    }
    if (a->mode == MEONG_MODE_RWEE) {
        a->base_perms |= PERM_ALLOW_EXEC;
    }
    note(a, "mode %s", mode_str(a));
    a->dirty = 1;
}

void set_effort(App *a, const char *arg) {
    const char *current = effort_str(a);
    if (!arg || !*arg) {
        note(a, "thinking effort %s (off low medium high xhigh max; default clears)",
             current[0] ? current : "default");
        return;
    }
    const char *canon = effort_canon(arg);
    if (!canon) {
        note(a, "thinking effort must be off, low, medium, high, xhigh, max, or default");
        return;
    }
    int changed = strcmp(current, canon) != 0;
    a->effort = canon;
    state_save_state(a->model, a->effort);
    const char *label = effort_str(a);
    note(a, "thinking effort %s%s", label[0] ? label : "default",
         changed && has_request_history(a) ? " (prompt cache may reset)" : "");
    a->dirty = 1;
}

void refresh_models(App *a) {    int idx = msg_add(a, ROLE_NOTE, "refreshing models");
    ui_draw(a);
    char err[512];
    char **ids = NULL;
    ModelCaps *caps = NULL;
    int n = 0;
    if (models_fetch_live(&a->ep, &ids, &caps, &n, err, sizeof err) == 0) {
        models_replace(a, ids, caps, n);
        char buf[96];
        snprintf(buf, sizeof buf, "refreshed %d models", n);
        msg_set(&a->msgs[idx], buf);
        a->last_failed = 0;
        a->layout_dirty = 1;
        a->layout_from = 0;
        a->dirty = 1;
        picker_open(a);
    } else {
        Msg *m = &a->msgs[idx];
        msg_release(m);
        if (idx == a->nmsg - 1) {
            a->nmsg = idx;
        }
        a->layout_dirty = 1;
        a->layout_from = 0;
        a->dirty = 1;
        error_open(a, err, ERR_RETRY_MODELS);
    }
}

int retry_last(App *a) {
    if (a->streaming) {
        note(a, "wait for the current reply, or ctrl-c");
        return 0;
    }
    int i = a->nmsg - 1;
    while (i >= 0 && a->msgs[i].role != ROLE_USER) {
        i--;
    }
    if (i < 0) {
        note(a, "nothing to retry");
        return 0;
    }
    shell_jobs_reset();
    a->msg_gen++;
    for (int j = i + 1; j < a->nmsg; j++) {
        msg_release(&a->msgs[j]);
    }
    a->nmsg = i + 1;
    a->tool_round = 0;
    a->tool_pending = 0;
    a->tool_call_approved = 0;
    a->tool_call_pos = 0;
    a->tool_msg_idx = -1;
    a->shell_job = NULL;
    a->shell_msg_idx = -1;
    a->follow = 1;
    a->new_below = 0;
    /* The streaming draw throttle would otherwise reuse rows that point at
     * the just-freed reply; 0 forces the first frame to re-lay out. */
    a->last_layout = 0;
    return start_generation(a) == 0 ? 1 : 0;
}

void run_command(App *a, const char *cmdline) {
    char *copy = xstrdup(cmdline);
    char *cmd = copy;
    char *arg = strchr(cmd, ' ');
    if (arg) {
        *arg++ = '\0';
        arg = trim_ws(arg);
    }
    if (strcmp(cmd, "quit") == 0 || strcmp(cmd, "q") == 0 ||
        strcmp(cmd, "exit") == 0) {
        a->quit = 1;
    } else if (strcmp(cmd, "help") == 0 || strcmp(cmd, "?") == 0) {
        a->help_open = 1;
        a->picker_open = 0;
        a->effort_open = 0;
        a->mode_open = 0;
        a->pet_open = 0;
        a->model_open = 0;
        a->dirty = 1;
    } else if (strcmp(cmd, "model") == 0) {
        if (arg && *arg) {
            set_model(a, arg);
        } else {
            picker_open(a);
        }
    } else if (strcmp(cmd, "models") == 0) {
        refresh_models(a);
    } else if (strcmp(cmd, "system") == 0) {
        if (!arg || !*arg) {
            if (a->system_prompt && *a->system_prompt) {
                char buf[512];
                snprintf(buf, sizeof buf, "system: %.400s",
                         a->system_prompt);
                note(a, "%s", buf);
            } else {
                note(a, "no system prompt");
            }
        } else if (str_ieq(arg, "off")) {
            free(a->system_prompt);
            a->system_prompt = NULL;
            note(a, "system prompt cleared");
        } else {
            free(a->system_prompt);
            a->system_prompt = xstrdup(arg);
            note(a, "system prompt set (%d bytes)", (int)strlen(arg));
        }
    } else if (strcmp(cmd, "clear") == 0) {
        shell_jobs_reset();
        msgs_clear(a);
        title_reset(a);
    } else if (strcmp(cmd, "effort") == 0) {
        if (arg && *arg) {
            set_effort(a, arg);
        } else {
            effort_picker_open(a);
        }
    } else if (strcmp(cmd, "mode") == 0) {
        if (arg && *arg) {
            set_mode(a, arg);
        } else {
            mode_picker_open(a);
        }
    } else if (strcmp(cmd, "retry") == 0) {
        retry_last(a);
    } else if (strcmp(cmd, "jobs") == 0) {
        ShellJob *j = (ShellJob *)a->shell_job;
        pid_t pid = j ? shell_job_pid(j) : -1;
        if (pid > 0) {
            note(a, "shell: pid %ld running (%llu B, ctrl-c cancels)",
                 (long)pid, shell_job_bytes(j));
        } else {
            note(a, "no shell running");
        }
    } else if (strcmp(cmd, "killjob") == 0) {
        if (a->shell_job) {
            chat_shell_cancel(a);
            note(a, "shell cancelled");
        } else {
            note(a, "no shell running");
        }
    } else {
        note(a, "unknown command: %s", cmd);
    }
    free(copy);
}

/* label_len = sizeof n: the leading "/" adds one byte, sizeof counts the NUL. */
#define SLASH_CMD(n, a, d) {n, a, d, "/" n, (unsigned char)sizeof(n)}

static const SlashCmd CMDS[] = {
    SLASH_CMD("model", "[id]", "pick a model, or switch directly"),
    SLASH_CMD("models", "", "refresh the gateway model list"),
    SLASH_CMD("system", "[p]", "show, set, or clear the system prompt"),
    SLASH_CMD("effort", "[level]", "set thinking effort"),
    SLASH_CMD("mode", "[default|Read-Only|RWE|RWEE]", "set permission mode"),
    SLASH_CMD("clear", "", "forget the conversation"),
    SLASH_CMD("retry", "", "regenerate the last answer"),
    SLASH_CMD("jobs", "", "show the running shell, if any"),
    SLASH_CMD("killjob", "", "cancel the running shell"),
    SLASH_CMD("help", "", "this panel"),
    SLASH_CMD("quit", "", "leave Meong"),
};
enum { NCMDS = (int)(sizeof CMDS / sizeof CMDS[0]) };
_Static_assert(NCMDS <= SLASH_MAX, "slash table exceeds SLASH_MAX");

const SlashCmd *slash_cmds(int *n) {
    if (n) {
        *n = NCMDS;
    }
    return CMDS;
}

static int prefix_ci(const wchar_t *q, size_t qlen, const char *name) {
    for (size_t i = 0; i < qlen; i++) {
        wint_t wc = (wint_t)q[i];
        if (wc > 127) {
            return 0;
        }
        unsigned char c = (unsigned char)wc;
        if (c >= 'A' && c <= 'Z') {
            c = (unsigned char)(c + ('a' - 'A'));
        }
        if (!name[i] || c != (unsigned char)name[i]) {
            return 0;
        }
    }
    return 1;
}

int slash_matches(const App *a, int *idx, int cap) {
    if (a->ilen == 0 || a->input[0] != L'/') {
        return 0;
    }
    for (size_t i = 1; i < a->ilen; i++) {
        if (a->input[i] == L' ' || a->input[i] == L'\t') {
            return 0;
        }
    }
    int n = 0;
    for (int i = 0; i < NCMDS; i++) {
        if (!prefix_ci(a->input + 1, a->ilen - 1, CMDS[i].name)) {
            continue;
        }
        if (idx) {
            if (n >= cap) {
                break;
            }
            idx[n] = i;
        }
        n++;
    }
    return n;
}

int slash_open_list_at(const App *a, int rows, int cols, int *idx, int cap) {
    if (a->ilen == 0 || a->input[0] != L'/') {
        return 0;
    }
    if (a->cmd_hide || a->picker_open || a->help_open || a->pet_open ||
        a->model_open || a->effort_open || a->mode_open || a->error_open) {
        return 0;
    }
    int n = slash_matches(a, idx, cap);
    if (n == 0) {
        return 0;
    }
    if (rows < UI_MIN_ROWS || cols < UI_MIN_COLS ||
        chat_height(a, rows, cols) < n + 2) {
        return 0;
    }
    return n;
}

int slash_open_list(const App *a, int *idx, int cap) {
    int rows, cols;
    getmaxyx(stdscr, rows, cols);
    return slash_open_list_at(a, rows, cols, idx, cap);
}

int slash_open(const App *a) {
    if (a->ilen == 0 || a->input[0] != L'/') {
        return 0;
    }
    return slash_open_list(a, NULL, 0) != 0;
}

void slash_close(App *a) {
    a->cmd_hide = 1;
    a->cmd_sel = 0;
    a->dirty = 1;
}

void slash_move(App *a, int dir) {
    int n = slash_matches(a, NULL, 0);
    if (n == 0) {
        return;
    }
    if (a->cmd_sel >= n) {
        a->cmd_sel = n - 1;
    }
    a->cmd_sel += dir;
    if (a->cmd_sel < 0) {
        a->cmd_sel = 0;
    }
    if (a->cmd_sel >= n) {
        a->cmd_sel = n - 1;
    }
    a->dirty = 1;
}

static void complete_at(App *a, const SlashCmd *c) {
    wchar_t buf[16];
    size_t n = strlen(c->name);
    int space = c->arg[0] != '\0';
    if (n + 3 > sizeof buf / sizeof buf[0]) {
        return;
    }
    buf[0] = L'/';
    for (size_t i = 0; i < n; i++) {
        buf[i + 1] = (wchar_t)(unsigned char)c->name[i];
    }
    if (space) {
        buf[n + 1] = L' ';
    }
    buf[n + 1 + (size_t)space] = L'\0';
    input_set_text(a, buf, n + 1 + (size_t)space);
    a->cmd_hide = 1;
    a->cmd_sel = 0;
}

void slash_complete(App *a) {
    int idx[SLASH_MAX];
    int n = slash_matches(a, idx, SLASH_MAX);
    if (n == 0) {
        return;
    }
    if (a->cmd_sel >= n) {
        a->cmd_sel = n - 1;
    }
    complete_at(a, &CMDS[idx[a->cmd_sel]]);
}

static int token_is(const App *a, const char *name) {
    size_t n = strlen(name);
    if (a->ilen != n + 1) {
        return 0;
    }
    for (size_t i = 0; i < n; i++) {
        if (a->input[i + 1] != (wchar_t)(unsigned char)name[i]) {
            return 0;
        }
    }
    return 1;
}

void slash_accept(App *a) {
    int idx[SLASH_MAX];
    int n = slash_matches(a, idx, SLASH_MAX);
    if (n == 0) {
        submit_input(a);
        return;
    }
    if (a->cmd_sel >= n) {
        a->cmd_sel = n - 1;
    }
    const SlashCmd *c = &CMDS[idx[a->cmd_sel]];
    if (token_is(a, c->name)) {
        submit_input(a);
        return;
    }
    complete_at(a, c);
}

