/*
 * A cleared display buffer must reach the next draw.  finish_generation()
 * trims the reply (trim_trailing_ws -> md_reset frees Msg.disp) and sets
 * layout_from = 0 for the next layout pass, but drain_queue() starts the
 * next turn before that draw.  start_generation used to assign its user row
 * to layout_from unconditionally, skipping the cleared reply's rebuild and
 * leaving its rows pointing into freed bytes.  ASan caught draw_slice
 * reading one byte past the empty "" fallback; the slow-stream queue pty
 * test reproduces it end to end.  This is the same state, deterministically.
 */
#include "app/app.h"
#include "ui/ui.h"
#include "util/util.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>

#include "view.c"

static int fails;

static void check(int cond, const char *what) {
    printf("%s %s\n", cond ? "ok  " : "FAIL", what);
    if (!cond) {
        fails++;
    }
}

static size_t live_len(const App *a, const RLine *l) {
    const Msg *m = &a->msgs[l->msg];
    if (l->type == RL_REASON) {
        return m->rlen;
    }
    if (m->role == ROLE_ASSISTANT) {
        return m->dlen;
    }
    return m->len;
}

/* Every row must be a window inside the buffer draw_chat will use. */
static void rows_fit(App *a, const char *what) {
    for (int i = 0; i < a->nlines; i++) {
        RLine *l = &a->lines[i];
        if (l->msg < 0 || l->msg >= a->nmsg) {
            check(0, what);
            return;
        }
        size_t blen = live_len(a, l);
        if (l->off < 0 || l->len < 0 || (size_t)l->off + (size_t)l->len > blen) {
            printf("FAIL row %d: msg=%d type=%d off=%d len=%d live=%zu\n", i,
                   l->msg, l->type, l->off, l->len, blen);
            check(0, what);
            return;
        }
    }
    check(1, what);
}

static void free_app(App *a) {
    for (int i = 0; i < a->nmsg; i++) {
        msg_release(&a->msgs[i]);
    }
    free(a->msgs);
    free(a->lines);
}

static void case_trim_then_next_turn(void) {
    App a;
    memset(&a, 0, sizeof a);
    a.layout_width = 42;
    msg_add(&a, ROLE_USER, "first question");
    int ai = msg_add(&a, ROLE_ASSISTANT, "");
    a.gen_idx = ai;
    a.streaming = 1;
    a.msgs[ai].streaming = 1;
    static const char *chunks[] = {
        "slow reply ", "with enough words ", "to wrap over ", "a line or two",
        "   ",
    };
    for (unsigned i = 0; i < sizeof chunks / sizeof chunks[0]; i++) {
        msg_append(&a.msgs[ai], chunks[i], strlen(chunks[i]));
        a.layout_from = ai;
        a.layout_dirty = 1;
        layout_build(&a);
    }
    rows_fit(&a, "streamed rows stay inside the display buffer");
    int stale_row = -1;
    for (int i = 0; i < a.nlines; i++) {
        if (a.lines[i].msg == ai && a.lines[i].len > 0) {
            stale_row = i;
            break;
        }
    }
    check(stale_row >= 0, "the streamed reply has a text row");

    /* finish_generation: stop the stream, trim, invalidate for the next draw. */
    a.msgs[ai].streaming = 0;
    a.streaming = 0;
    trim_trailing_ws(&a.msgs[ai]);
    a.layout_dirty = 1;
    a.layout_from = 0;
    check(a.msgs[ai].disp == NULL, "trimming freed the display buffer");

    /* Last line of defense: a surviving row collapses to zero, never reads. */
    int off = a.lines[stale_row].off;
    int len = a.lines[stale_row].len;
    clamp_slice(&off, &len, a.msgs[ai].disp ? a.msgs[ai].dlen : 0);
    check(off == 0 && len == 0, "a cleared buffer clamps the row to zero");

    /* drain_queue starts the next turn before the next draw. */
    int u2 = msg_add(&a, ROLE_USER, "second question");
    msg_add(&a, ROLE_ASSISTANT, "");
    layout_turn_start(&a, u2);
    a.layout_dirty = 1;
    layout_build(&a);

    Msg *m1 = &a.msgs[ai];
    check(m1->disp != NULL && m1->dlen > 0,
          "the trimmed reply was rebuilt before the new turn drew");
    check(m1->dlen > 0 && m1->disp[m1->dlen - 1] == '\n',
          "the rebuilt display ends on a line start");
    rows_fit(&a, "every row after the new turn is inside its live text");
    check(a.layout_from == a.nmsg, "the layout cursor was consumed");
    free_app(&a);
}

static void case_clamp(void) {
    int off = 3;
    int len = 10;
    clamp_slice(&off, &len, 5);
    check(off == 3 && len == 2, "clamp keeps the head and trims the tail");

    off = 9;
    len = 4;
    clamp_slice(&off, &len, 5);
    check(off == 5 && len == 0, "clamp moves a past-end offset to the end");

    off = 0;
    len = 7;
    clamp_slice(&off, &len, 0);
    check(off == 0 && len == 0, "an empty buffer draws nothing");

    off = -1;
    len = 3;
    clamp_slice(&off, &len, 5);
    check(off >= 0 && len >= 0 && off + len <= 5,
          "a negative window stays inside the buffer");
}

static void case_cursor_only_moves_back(void) {
    App a;
    memset(&a, 0, sizeof a);
    a.nmsg = 3;
    a.layout_from = 1;
    layout_turn_start(&a, 2);
    check(a.layout_from == 1, "a pending rebuild is not raised");
    a.layout_from = 3;
    layout_turn_start(&a, 2);
    check(a.layout_from == 2, "a current cursor moves to the new turn");
    layout_turn_start(&a, -5);
    check(a.layout_from == 0, "a negative turn start rebuilds from zero");
}

int main(void) {
    case_trim_then_next_turn();
    case_clamp();
    case_cursor_only_moves_back();
    printf(fails ? "FAILED: %d layout clear check(s)\n"
                 : "LAYOUT CLEAR CHECKS OK\n",
           fails);
    return fails != 0;
}
