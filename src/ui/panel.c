#include "ui/ui.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "chat/chat.h"

#define SLASH_DCOL 17

void panel_frame(App *a, int px, int py, int w, int h,
                 const char *title, int shadow) {
    if (shadow && a->color && COLORS >= 256) {
        wattrset(stdscr, pair_attr(a, P_SHADOW));
        for (int y = py + 1; y <= py + h; y++) {
            for (int x = px + 1; x <= px + w; x++) {
                if (y >= 0 && y < LINES && x >= 0 && x < COLS) {
                    mvaddch(y, x, ' ');
                }
            }
        }
    }
    if (a->color) {
        wattrset(stdscr, pair_attr(a, P_PANEL));
    } else {
        wattrset(stdscr, 0);
    }
    for (int y = py; y < py + h; y++) {
        mvhline(y, px, ' ', w);
    }
    wattrset(stdscr, pair_attr(a, P_PANEL_BORDER) | A_BOLD);
    if (a->unicode) {
        mvaddstr(py, px, "┌");
        for (int i = 1; i < w - 1; i++) {
            mvaddstr(py, px + i, "─");
        }
        mvaddstr(py, px + w - 1, "┐");
        for (int y = py + 1; y < py + h - 1; y++) {
            mvaddstr(y, px, "│");
            mvaddstr(y, px + w - 1, "│");
        }
        mvaddstr(py + h - 1, px, "└");
        for (int i = 1; i < w - 1; i++) {
            mvaddstr(py + h - 1, px + i, "─");
        }
        mvaddstr(py + h - 1, px + w - 1, "┘");
    } else {
        mvaddstr(py, px, "+");
        for (int i = 1; i < w - 1; i++) {
            mvaddch(py, px + i, '-');
        }
        mvaddstr(py, px + w - 1, "+");
        for (int y = py + 1; y < py + h - 1; y++) {
            mvaddstr(y, px, "|");
            mvaddstr(y, px + w - 1, "|");
        }
        mvaddstr(py + h - 1, px, "+");
        for (int i = 1; i < w - 1; i++) {
            mvaddch(py + h - 1, px + i, '-');
        }
        mvaddstr(py + h - 1, px + w - 1, "+");
    }
    if (title && *title) {
        wattrset(stdscr, pair_attr(a, P_PANEL_ACCENT) | A_BOLD);
        mvaddnstr(py, px + 3, title, w - 6);
    }
}

static void picker_recompute(App *a) {
    a->pick_n = 0;
    for (int i = 0; i < a->nmodels; i++) {
        if (a->picker_filter_len == 0 ||
            str_contains_ci(a->models[i], a->picker_filter)) {
            a->pick_matches[a->pick_n++] = i;
        }
    }
    if (a->pick_n == 0) {
        a->picker_sel = 0;
    } else if (a->picker_sel >= a->pick_n) {
        a->picker_sel = a->pick_n - 1;
    } else if (a->picker_sel < 0) {
        a->picker_sel = 0;
    }
}

void picker_filter_backspace(App *a) {
    if (a->picker_filter_len <= 0) {
        return;
    }
    a->picker_filter_len--;
    while (a->picker_filter_len > 0 &&
           (a->picker_filter[a->picker_filter_len] & 0xC0) == 0x80) {
        a->picker_filter_len--;
    }
    a->picker_filter[a->picker_filter_len] = '\0';
    picker_recompute(a);
}

void picker_filter_clear(App *a) {
    a->picker_filter_len = 0;
    a->picker_filter[0] = '\0';
    picker_recompute(a);
}

void picker_filter_append(App *a, char c) {
    if (a->picker_filter_len + 1 >= (int)sizeof a->picker_filter) {
        return;
    }
    a->picker_filter[a->picker_filter_len++] = c;
    a->picker_filter[a->picker_filter_len] = '\0';
    a->picker_sel = 0;
    a->picker_scroll = 0;
    picker_recompute(a);
}

void picker_open(App *a) {
    a->picker_open = 1;
    a->help_open = 0;
    a->pet_open = 0;
    a->model_open = 0;
    a->effort_open = 0;
    a->mode_open = 0;
    a->picker_filter[0] = '\0';
    a->picker_filter_len = 0;
    a->picker_sel = 0;
    a->picker_scroll = 0;
    free(a->pick_matches);
    a->pick_matches = xcalloc((size_t)(a->nmodels > 0 ? a->nmodels : 1),
                              sizeof *a->pick_matches);
    picker_recompute(a);
    for (int i = 0; i < a->pick_n; i++) {
        if (strcmp(a->models[a->pick_matches[i]], a->model) == 0) {
            a->picker_sel = i;
            break;
        }
    }
    a->dirty = 1;
}

void picker_close(App *a) {
    a->picker_open = 0;
    a->dirty = 1;
}

#define EFFORT_OPTIONS (EFFORT_COUNT + 1)

static const char *effort_option(int i) {
    return i == 0 ? "default" : EFFORT_LEVELS[i - 1];
}

static int effort_index(const App *a) {
    for (int i = 0; i < EFFORT_COUNT; i++) {
        if (a->effort == EFFORT_LEVELS[i]) {
            return i + 1;
        }
    }
    return 0;
}

void effort_picker_open(App *a) {
    a->effort_open = 1;
    a->effort_sel = effort_index(a);
    a->mode_open = 0;
    a->help_open = 0;
    a->picker_open = 0;
    a->pet_open = 0;
    a->model_open = 0;
    a->dirty = 1;
}

void mode_picker_open(App *a) {
    a->mode_open = 1;
    a->mode_sel = a->mode >= 0 && a->mode < MODE_COUNT ? a->mode
                                                       : MEONG_MODE_DEFAULT;
    a->effort_open = 0;
    a->help_open = 0;
    a->picker_open = 0;
    a->pet_open = 0;
    a->model_open = 0;
    a->dirty = 1;
}

void mode_picker_close(App *a) {
    a->mode_open = 0;
    a->dirty = 1;
}

void mode_picker_move(App *a, int dir) {
    int sel = a->mode_sel + dir;
    if (sel < 0) {
        sel = 0;
    } else if (sel >= MODE_COUNT) {
        sel = MODE_COUNT - 1;
    }
    if (sel != a->mode_sel) {
        a->mode_sel = sel;
        a->dirty = 1;
    }
}

void mode_picker_accept(App *a) {
    const char *choice = MODE_NAMES[a->mode_sel];
    a->mode_open = 0;
    a->dirty = 1;
    set_mode(a, choice);
}

void effort_picker_close(App *a) {
    a->effort_open = 0;
    a->dirty = 1;
}

void effort_picker_move(App *a, int dir) {
    int sel = a->effort_sel + dir;
    if (sel < 0) {
        sel = 0;
    } else if (sel >= EFFORT_OPTIONS) {
        sel = EFFORT_OPTIONS - 1;
    }
    if (sel != a->effort_sel) {
        a->effort_sel = sel;
        a->dirty = 1;
    }
}

void effort_picker_accept(App *a) {
    const char *choice = effort_option(a->effort_sel);
    a->effort_open = 0;
    a->dirty = 1;
    set_effort(a, choice);
}

void effort_picker_draw(App *a, int rows, int cols) {
    int w = cols - 4;
    if (w > 34) {
        w = 34;
    }
    if (w < 30) {
        return;
    }
    int h = EFFORT_OPTIONS + 2;
    if (rows < h + 1) {
        return;
    }
    int px = (cols - w) / 2;
    int py = (rows - h) / 2;
    panel_frame(a, px, py, w, h, " choose thinking effort ", 1);
    for (int i = 0; i < EFFORT_OPTIONS; i++) {
        int y = py + 1 + i;
        int sel = i == a->effort_sel;
        if (sel) {
            attr_t sa = a->color ? pair_attr(a, P_SEL) : (attr_t)A_REVERSE;
            wattrset(stdscr, sa);
            mvhline(y, px + 1, ' ', w - 2);
            wattrset(stdscr, sa | A_BOLD);
            mvaddstr(y, px + 2, a->unicode ? "› " : "> ");
            mvaddstr(y, px + 4, effort_option(i));
        } else {
            wattrset(stdscr, pair_attr(a, P_PANEL));
            mvhline(y, px + 1, ' ', w - 2);
            wattrset(stdscr, pair_attr(a, P_PANEL_ACCENT));
            mvaddstr(y, px + 2, "  ");
            mvaddstr(y, px + 4, effort_option(i));
        }
    }
    a->cursor_on = 0;
}

void mode_picker_draw(App *a, int rows, int cols) {
    int w = cols - 4;
    if (w > 34) {
        w = 34;
    }
    if (w < 30) {
        return;
    }
    int h = MODE_COUNT + 2;
    if (rows < h + 1) {
        return;
    }
    int px = (cols - w) / 2;
    int py = (rows - h) / 2;
    panel_frame(a, px, py, w, h, " choose permission mode ", 1);
    for (int i = 0; i < MODE_COUNT; i++) {
        int y = py + 1 + i;
        int sel = i == a->mode_sel;
        if (sel) {
            attr_t sa = a->color ? pair_attr(a, P_SEL) : (attr_t)A_REVERSE;
            wattrset(stdscr, sa);
            mvhline(y, px + 1, ' ', w - 2);
            wattrset(stdscr, sa | A_BOLD);
            mvaddstr(y, px + 2, a->unicode ? "› " : "> ");
            mvaddstr(y, px + 4, MODE_NAMES[i]);
        } else {
            wattrset(stdscr, pair_attr(a, P_PANEL));
            mvhline(y, px + 1, ' ', w - 2);
            wattrset(stdscr, pair_attr(a, P_PANEL_ACCENT));
            mvaddstr(y, px + 2, "  ");
            mvaddstr(y, px + 4, MODE_NAMES[i]);
        }
    }
    a->cursor_on = 0;
}

void picker_draw(App *a, int rows, int cols) {
    int w = cols - 4;
    if (w > 78) {
        w = 78;
    }
    int h = rows - 4;
    if (h > 22) {
        h = 22;
    }
    if (w < 24 || h < 8) {
        return;
    }
    int px = (cols - w) / 2;
    int py = (rows - h) / 2;
    panel_frame(a, px, py, w, h, " choose a model ", 1);
    int fy = py + 1;
    wattrset(stdscr, pair_attr(a, P_PANEL_DIM));
    mvaddstr(fy, px + 2, "filter");
    int fx = px + 9;
    int fmax = px + w - 2;
    if (a->picker_filter_len == 0) {
        wattrset(stdscr, pair_attr(a, P_PANEL_DIM));
        mvaddnstr(fy, fx, "type to filter", fmax - fx + 1);
        a->cur_y = fy;
        a->cur_x = fx;
    } else {
        int avail = fmax - fx + 1;
        int len = a->picker_filter_len;
        int start = 0;
        while (len - start > avail) {
            start++;
        }
        wattrset(stdscr, pair_attr(a, P_PANEL));
        mvaddnstr(fy, fx, a->picker_filter + start, avail);
        a->cur_y = fy;
        a->cur_x = fx + (len - start);
        if (a->cur_x > fmax) {
            a->cur_x = fmax;
        }
    }
    wattrset(stdscr, pair_attr(a, P_PANEL_DIM));
    if (a->unicode) {
        mvaddstr(py + 2, px, "├");
        for (int i = 1; i < w - 1; i++) {
            mvaddstr(py + 2, px + i, "─");
        }
        mvaddstr(py + 2, px + w - 1, "┤");
    } else {
        mvaddstr(py + 2, px, "+");
        for (int i = 1; i < w - 1; i++) {
            mvaddch(py + 2, px + i, '-');
        }
        mvaddstr(py + 2, px + w - 1, "+");
    }
    int list_y = py + 3;
    int list_h = h - 5;
    if (list_h < 0) {
        list_h = 0;
    }
    if (a->picker_sel < a->picker_scroll) {
        a->picker_scroll = a->picker_sel;
    }
    if (list_h > 0 && a->picker_sel >= a->picker_scroll + list_h) {
        a->picker_scroll = a->picker_sel - list_h + 1;
    }
    if (a->pick_n == 0) {
        wattrset(stdscr, pair_attr(a, P_PANEL_DIM));
        mvaddnstr(list_y, px + 3, "no matches", w - 6);
    }
    for (int row = 0; row < list_h; row++) {
        int idx = a->picker_scroll + row;
        int y = list_y + row;
        if (idx >= a->pick_n) {
            break;
        }
        int mi = a->pick_matches[idx];
        const char *id = a->models[mi];
        int sel = idx == a->picker_sel;
        if (sel) {
            attr_t selattr =
                a->color ? pair_attr(a, P_SEL) : (attr_t)A_REVERSE;
            wattrset(stdscr, selattr);
            mvhline(y, px + 1, ' ', w - 2);
            wattrset(stdscr, selattr | A_BOLD);
            mvaddstr(y, px + 2, a->unicode ? "› " : "> ");
            mvaddnstr(y, px + 4, id, w - 6);
        } else {
            wattrset(stdscr, pair_attr(a, P_PANEL));
            mvhline(y, px + 1, ' ', w - 2);
            mvaddstr(y, px + 2, "  ");
            char label[32];
            backend_label(id, label, sizeof label);
            const char *slash = strchr(id, '/');
            int plen = slash ? (int)(slash - id) + 1 : 0;
            wattrset(stdscr, pair_attr(a, chip_pair(label)) | A_BOLD);
            mvaddnstr(y, px + 4, id, plen);
            wattrset(stdscr, pair_attr(a, P_PANEL));
            int rest = w - 6 - plen;
            if (rest > 0) {
                mvaddnstr(y, px + 4 + plen, id + plen, rest);
            }
        }
    }
    wattrset(stdscr, pair_attr(a, P_PANEL_DIM));
    char info[96];
    int shown = a->pick_n > 0 ? a->picker_sel + 1 : 0;
    snprintf(info, sizeof info, "%d/%d  %s%s  enter  esc", shown, a->pick_n,
             sym_arrow_up(a), sym_arrow_down(a));
    mvaddnstr(py + h - 2, px + 3, info, w - 6);
    if (a->picker_scroll > 0) {
        int on_sel = a->picker_scroll == a->picker_sel;
        if (a->color) {
            wattrset(stdscr, pair_attr(a, on_sel ? P_SEL : P_PANEL_DIM));
        } else {
            wattrset(stdscr, on_sel ? A_REVERSE : A_DIM);
        }
        mvaddstr(list_y, px + w - 2, sym_arrow_up(a));
    }
    if (a->picker_scroll + list_h < a->pick_n) {
        int on_sel = a->picker_scroll + list_h - 1 == a->picker_sel;
        if (a->color) {
            wattrset(stdscr, pair_attr(a, on_sel ? P_SEL : P_PANEL_DIM));
        } else {
            wattrset(stdscr, on_sel ? A_REVERSE : A_DIM);
        }
        mvaddstr(list_y + list_h - 1, px + w - 2, sym_arrow_down(a));
    }
    a->cursor_on = 1;
}

void help_draw(App *a, int rows, int cols) {
    int w = cols - 6;
    if (w > 72) {
        w = 72;
    }
    int h = rows - 4;
    if (h > 26) {
        h = 26;
    }
    if (w < 30 || h < 10) {
        return;
    }
    int px = (cols - w) / 2;
    int py = (rows - h) / 2;
    panel_frame(a, px, py, w, h, " Meong | help ", 1);
    const char *lines[] = {
        "commands",
        "  /model [id]    pick a model, or switch directly",
        "  /models        refresh the gateway model list",
        "  /system [p]    show, set, or clear ('off') the system prompt",
        "  /effort [lvl]  pick or set the thinking effort",
        "  /mode [m]      permission mode: default, Read-Only, RWE, or RWEE",
        "  /clear         forget the conversation",
        "  /retry         regenerate the last answer",
        "  /help          this panel",
        "  /quit          leave Meong",
        "",
        "keys",
        "  /              command menu (up/down, enter)",
        "  ?              help (empty composer)",
        "  enter          send, or queue while replying",
        "  permission     arrows choose, enter, y/n/a, or click",
        "  tab            model picker / slash complete",
        "  pgup / pgdn    scroll the conversation",
        "  ctrl-g / ctrl-t jump to bottom / top",
        "  ctrl-c         cancel a reply, or quit when idle",
        "  ctrl-l         redraw",
        "  ctrl-o/click   fold reasoning; f1 pets Meong",
        "  f2             model capabilities (or click the footer model)",
        "  f3 / click     choose permission mode (or click its label)",
        "press any key to close",
    };
    int n = (int)(sizeof lines / sizeof lines[0]);
    int y = py + 1;
    for (int i = 0; i < n && y < py + h - 1; i++, y++) {
        int header = (strcmp(lines[i], "commands") == 0 ||
                      strcmp(lines[i], "keys") == 0);
        if (header) {
            wattrset(stdscr, pair_attr(a, P_PANEL_ACCENT) | A_BOLD);
        } else {
            wattrset(stdscr, pair_attr(a, P_PANEL));
        }
        mvaddnstr(y, px + 3, lines[i], w - 6);
    }
    a->cursor_on = 0;
}

void slash_draw(App *a, int rows, int cols, const int *idx, int n) {
    if (n == 0) {
        return;
    }
    int w = cols - 2;
    if (w > 58) {
        w = 58;
    }
    if (w < 24) {
        return;
    }
    int h = n + 2;
    int py = chat_height(a, rows, cols) - h + 1;
    if (py < 1) {
        return;
    }
    int px = 1;
    panel_frame(a, px, py, w, h, NULL, 0);
    a->cmd_y0 = py;
    a->cmd_x0 = px;
    a->cmd_w = w;
    a->cmd_h = h;
    if (a->cmd_sel < 0) {
        a->cmd_sel = 0;
    }
    if (a->cmd_sel >= n) {
        a->cmd_sel = n - 1;
    }
    const SlashCmd *tab = slash_cmds(NULL);
    for (int i = 0; i < n; i++) {
        const SlashCmd *c = &tab[idx[i]];
        int y = py + 1 + i;
        int sel = i == a->cmd_sel;
        if (sel) {
            attr_t sa = a->color ? pair_attr(a, P_SEL) : (attr_t)A_REVERSE;
            wattrset(stdscr, sa);
            mvhline(y, px + 1, ' ', w - 2);
            wattrset(stdscr, sa | A_BOLD);
            mvaddstr(y, px + 2, a->unicode ? "› " : "> ");
            mvaddstr(y, px + 4, c->label);
            if (c->arg[0]) {
                wattrset(stdscr, sa);
                mvaddstr(y, px + 4 + c->label_len + 1, c->arg);
            }
            wattrset(stdscr, sa);
            mvaddnstr(y, px + SLASH_DCOL, c->desc, w - SLASH_DCOL - 1);
        } else {
            wattrset(stdscr, pair_attr(a, P_PANEL));
            mvhline(y, px + 1, ' ', w - 2);
            wattrset(stdscr, pair_attr(a, P_PANEL_ACCENT) | A_BOLD);
            mvaddstr(y, px + 2, "  ");
            mvaddstr(y, px + 4, c->label);
            if (c->arg[0]) {
                wattrset(stdscr, pair_attr(a, P_PANEL_DIM));
                mvaddstr(y, px + 4 + c->label_len + 1, c->arg);
            }
            wattrset(stdscr, pair_attr(a, P_PANEL_DIM));
            mvaddnstr(y, px + SLASH_DCOL, c->desc, w - SLASH_DCOL - 1);
        }
    }
}

