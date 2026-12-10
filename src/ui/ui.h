#ifndef MEONG_UI_H
#define MEONG_UI_H

#include <curses.h>
#include <stddef.h>
#include <wchar.h>

#include "app/app.h"

#define UI_MIN_ROWS 10
#define UI_MIN_COLS 36

enum {
    P_USER = 1,
    P_AI,
    P_DIM,
    P_ACCENT,
    P_ERROR,
    P_CODE,
    P_FENCE,
    P_NOTE,
    P_BORDER,
    P_OK,
    P_WAIT,
    P_HEADER,
    P_BRAND,
    P_SEL,
    P_BASE,
    P_PANEL,
    P_PANEL_DIM,
    P_PANEL_ACCENT,
    P_PANEL_BORDER,
    P_PANEL_WARN,
    P_SHADOW,
    P_HOK,
    P_HWAIT,
    P_CHIP_CC,
    P_CHIP_OC,
    P_CHIP_KILO,
    P_CHIP_BOB,
    P_CHIP_MISTRAL,
    P_CHIP_OTHER,
    P_ERR,
    P_EFFORT,
};

static inline attr_t pair_attr(const App *a, int pair) {
    return a->color ? COLOR_PAIR(pair) : 0;
}

/* U+EEED nf-fa-cat; Nerd Font mono glyphs are one cell wide */
static inline const char *sym_brand_icon(const App *a) {
    return a->nerd ? "\xEE\xBB\xAD" : "";
}

/* U+F0ECD nf-md-shield_alert_outline marks the permission card title; the
 * leading space keeps the glyph off the border corner */
static inline const char *sym_perm_shield(const App *a) {
    return a->nerd ? " \xF3\xB0\xBB\x8D" : "";
}

static inline const char *sym_user(const App *a) {
    return a->unicode ? "◑" : ">";
}

static inline const char *sym_ai(const App *a) {
    return a->unicode ? "✦" : "+";
}

static inline const char *sym_think(const App *a) {
    return a->unicode ? "○" : "o";
}

static inline const char *sym_fold_closed(const App *a) {
    return a->unicode ? "▸" : ">";
}

static inline const char *sym_fold_open(const App *a) {
    return a->unicode ? "▾" : "v";
}

static inline const char *sym_status(const App *a) {
    return a->unicode ? "●" : "*";
}

static inline const char *sym_err(const App *a) {
    return a->unicode ? "!" : "!";
}

static inline const char *sym_gutter(const App *a) {
    return a->unicode ? "▎" : "|";
}

static inline const char *sym_reason_gutter(const App *a) {
    return a->unicode ? "│" : "|";
}

static inline const char *sym_reason_close(const App *a) {
    return a->unicode ? "╰─" : "`-";
}

static inline const char *sym_cursor(const App *a) {
    return a->unicode ? "▌" : "#";
}

static inline const char *sym_dot(const App *a) {
    return a->unicode ? "·" : "-";
}

static inline const char *sym_arrow_down(const App *a) {
    return a->unicode ? "↓" : "v";
}

static inline const char *sym_arrow_up(const App *a) {
    return a->unicode ? "↑" : "^";
}

static inline const char *sym_tool_ok(const App *a) {
    return a->unicode ? "✓" : "+";
}

static inline const char *sym_tool_err(const App *a) {
    return a->unicode ? "✗" : "x";
}

static inline const char *sym_tool_ask(const App *a) {
    return "?";
}

static inline const char *sym_tree_mid(const App *a) {
    return a->unicode ? "├" : "|";
}

static inline const char *sym_tree_last(const App *a) {
    return a->unicode ? "╰" : "`";
}

static inline const char *sym_tree_bar(const App *a) {
    return a->unicode ? "│" : "|";
}

static inline const char *sym_tree_h(const App *a) {
    return a->unicode ? "─" : "-";
}

static inline const char *sym_box_v(const App *a) {
    return a->unicode ? "│" : "|";
}

static inline const char *sym_box_h(const App *a) {
    return a->unicode ? "─" : "-";
}

static inline const char *sym_box_tl(const App *a) {
    return a->unicode ? "┌" : "+";
}

static inline const char *sym_box_tr(const App *a) {
    return a->unicode ? "┐" : "+";
}

static inline const char *sym_box_bl(const App *a) {
    return a->unicode ? "└" : "+";
}

static inline const char *sym_box_br(const App *a) {
    return a->unicode ? "┘" : "+";
}

int ui_init(App *a);
void ui_draw(App *a);

/* Live-exec pump: cbreak + SIGINT while a child runs, Esc/ctrl-c cancel,
 * KEY_RESIZE redraws. Nothing else is serviced. */
void ui_run_begin(void);
void ui_run_end(void);
int ui_run_pump(void *ud);

void backend_label(const char *model, char *out, size_t cap);
int header_mid(char *buf, size_t cap, const char *mid, int midmax,
               int unicode);
int chip_pair(const char *label);
void fmt_elapsed(double sec, char *out, size_t cap);
int chat_height(const App *a, int rows, int cols);

void draw_scrollbar(App *a, int y0, int h, int rows, int cols);
void draw_splash(App *a, int y0, int h, int cols);
void draw_chat(App *a, int rows, int cols);
void layout_turn_start(App *a, int from);
int chat_click(App *a, int y);
void chat_toggle_fold(App *a);
int draw_slice(App *a, int y, int x, const char *s, int off, int len,
               int maxx, int pair, int attr, unsigned mask, int md);
void panel_frame(App *a, int px, int py, int w, int h,
                 const char *title, int shadow);

void picker_open(App *a);
void picker_close(App *a);
void picker_filter_backspace(App *a);
void picker_filter_clear(App *a);
void picker_filter_append(App *a, char c);
void picker_draw(App *a, int rows, int cols);
void effort_picker_open(App *a);
void effort_picker_close(App *a);
void effort_picker_move(App *a, int dir);
void effort_picker_accept(App *a);
void effort_picker_draw(App *a, int rows, int cols);
void help_draw(App *a, int rows, int cols);
void pet_draw(App *a, int rows, int cols);
void model_info_open(App *a);
void model_info_draw(App *a, int rows, int cols);
void error_open(App *a, const char *text, int action);
void error_close(App *a);
void error_draw(App *a, int rows, int cols);
void error_key(App *a, wint_t wch, int special);
int error_click(App *a, int y, int x);
void slash_draw(App *a, int rows, int cols, const int *idx, int n);

void history_free(App *a);
void history_add(App *a, const wchar_t *s, size_t n);
void history_move(App *a, int dir);
void input_insert(App *a, wchar_t wc);
void input_backspace(App *a);
void input_del(App *a);
void input_kill_word(App *a);
void input_set_text(App *a, const wchar_t *s, size_t n);
void input_reset(App *a);
void chat_scroll(App *a, int lines);
void scroll_bottom(App *a);

#endif
