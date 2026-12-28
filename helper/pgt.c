/* pgt.c - thin batching layer between Pharo's uFFI and libghostty-vt 1.1.0.
 *
 * Why it exists: ghostty_render_state_* needs several C calls per cell. Here a
 * whole frame is one FFI call that writes the dirty rows straight into a
 * WordArray owned by the image. Terminal effects (replies to the PTY, bell,
 * title, render hold) are recorded in C, so no FFI callbacks reach the image.
 *
 * Not thread safe: all calls for one PgtTerminal must come from one OS thread
 * (uFFI's same-thread runner does that).
 */
#include <stdbool.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>
#include <ghostty/vt.h>

#define PGT_API __attribute__((visibility("default")))
#define PGT_ABI_VERSION 1

/* Words of the frame header; keep in step with GhosttyVTTerminal>>#header. */
enum {
  H_DIRTY = 0, H_COLS, H_ROWS, H_CURSOR_X, H_CURSOR_Y, H_CURSOR_VISIBLE,
  H_CURSOR_STYLE, H_CURSOR_COLOR, H_FOREGROUND, H_BACKGROUND, H_CLUSTER_BYTES,
  H_ALTERNATE, H_MOUSE, H_BELLS, H_TITLES, H_SCROLL_TOTAL, H_SCROLL_OFFSET,
  H_SCROLL_LEN, H_CURSOR_WIDE_TAIL, H_CURSOR_BLINKING, H_COUNT
};

/* Cell = 4 words: codepoint, foreground 0xRRGGBB, background 0xRRGGBB, attrs.
 * attrs: bits 0-15 GhosttyStyleFlags, 16-17 GhosttyCellWide, 18 selected,
 * 19 has a background of its own, 20 cluster (full text in the cluster pool). */
enum { CELL_WORDS = 4 };
#define ATTR_WIDE_SHIFT 16
#define ATTR_SELECTED (1u << 18)
#define ATTR_OWN_BG (1u << 19)
#define ATTR_CLUSTER (1u << 20)
#define NO_COLOR 0xFFFFFFFFu

typedef struct {
  GhosttyTerminal terminal;
  GhosttyRenderState state;
  GhosttyRenderStateRowIterator rows;
  GhosttyRenderStateRowCells cells;
  GhosttyKeyEncoder key_encoder;
  GhosttyKeyEvent key_event;
  GhosttyMouseEncoder mouse_encoder;
  GhosttyMouseEvent mouse_event;
  uint8_t *reply;               /* bytes the terminal wants written to the PTY */
  size_t reply_len, reply_cap;
  uint32_t bells, titles, dropped;
  uint16_t cols, height;
  uint32_t cell_w, cell_h;
  bool held;
} PgtTerminal;

static uint32_t rgb(GhosttyColorRgb c) {
  return ((uint32_t)c.r << 16) | ((uint32_t)c.g << 8) | c.b;
}

static uint32_t halfway(uint32_t a, uint32_t b) {
  return ((a & 0xFEFEFE) >> 1) + ((b & 0xFEFEFE) >> 1);
}

/* ---- effects ---- */

static void on_write_pty(GhosttyTerminal t, void *u, const uint8_t *data, size_t len) {
  PgtTerminal *p = u; (void)t;
  if (p->reply_len + len > p->reply_cap) {
    size_t cap = p->reply_cap ? p->reply_cap : 256;
    while (cap < p->reply_len + len) cap *= 2;
    uint8_t *grown = realloc(p->reply, cap);
    if (!grown) { p->dropped++; return; }
    p->reply = grown; p->reply_cap = cap;
  }
  memcpy(p->reply + p->reply_len, data, len);
  p->reply_len += len;
}
static void on_bell(GhosttyTerminal t, void *u) { (void)t; ((PgtTerminal *)u)->bells++; }
static void on_title(GhosttyTerminal t, void *u) { (void)t; ((PgtTerminal *)u)->titles++; }
static void on_hold(GhosttyTerminal t, void *u, bool held) { (void)t; ((PgtTerminal *)u)->held = held; }
static bool on_size(GhosttyTerminal t, void *u, GhosttySizeReportSize *out) {
  PgtTerminal *p = u; (void)t;
  out->rows = p->height; out->columns = p->cols;
  out->cell_width = p->cell_w; out->cell_height = p->cell_h;
  return true;
}

/* ---- lifecycle ---- */

PGT_API int pgt_abi_version(void) { return PGT_ABI_VERSION; }

PGT_API void pgt_free(PgtTerminal *p) {
  if (!p) return;
  ghostty_mouse_event_free(p->mouse_event);
  ghostty_mouse_encoder_free(p->mouse_encoder);
  ghostty_key_event_free(p->key_event);
  ghostty_key_encoder_free(p->key_encoder);
  ghostty_render_state_row_cells_free(p->cells);
  ghostty_render_state_row_iterator_free(p->rows);
  ghostty_render_state_free(p->state);
  ghostty_terminal_free(p->terminal);
  free(p->reply);
  free(p);
}

PGT_API int pgt_resize(PgtTerminal *p, uint32_t cols, uint32_t rows, uint32_t cell_w, uint32_t cell_h) {
  if (!p || cols == 0 || rows == 0 || cols > 65535 || rows > 65535) return GHOSTTY_INVALID_VALUE;
  int r = ghostty_terminal_resize(p->terminal, cols, rows, cell_w, cell_h);
  if (r == GHOSTTY_SUCCESS) { p->cols = cols; p->height = rows; p->cell_w = cell_w; p->cell_h = cell_h; }
  return r;
}

PGT_API PgtTerminal *pgt_new(uint32_t cols, uint32_t rows, uint32_t cell_w, uint32_t cell_h, uint64_t scrollback_bytes) {
  if (cols == 0 || rows == 0 || cols > 65535 || rows > 65535) return NULL;
  PgtTerminal *p = calloc(1, sizeof *p);
  if (!p) return NULL;
  if (ghostty_terminal_new(NULL, &p->terminal, cols, rows) != GHOSTTY_SUCCESS
      || ghostty_render_state_new(NULL, &p->state) != GHOSTTY_SUCCESS
      || ghostty_render_state_row_iterator_new(NULL, &p->rows) != GHOSTTY_SUCCESS
      || ghostty_render_state_row_cells_new(NULL, &p->cells) != GHOSTTY_SUCCESS
      || ghostty_key_encoder_new(NULL, &p->key_encoder) != GHOSTTY_SUCCESS
      || ghostty_key_event_new(NULL, &p->key_event) != GHOSTTY_SUCCESS
      || ghostty_mouse_encoder_new(NULL, &p->mouse_encoder) != GHOSTTY_SUCCESS
      || ghostty_mouse_event_new(NULL, &p->mouse_event) != GHOSTTY_SUCCESS
      || pgt_resize(p, cols, rows, cell_w, cell_h) != GHOSTTY_SUCCESS) {
    pgt_free(p);
    return NULL;
  }
  size_t limit = scrollback_bytes;
  ghostty_terminal_set(p->terminal, GHOSTTY_TERMINAL_OPT_USERDATA, p);
  ghostty_terminal_set(p->terminal, GHOSTTY_TERMINAL_OPT_WRITE_PTY, (const void *)on_write_pty);
  ghostty_terminal_set(p->terminal, GHOSTTY_TERMINAL_OPT_BELL, (const void *)on_bell);
  ghostty_terminal_set(p->terminal, GHOSTTY_TERMINAL_OPT_TITLE_CHANGED, (const void *)on_title);
  ghostty_terminal_set(p->terminal, GHOSTTY_TERMINAL_OPT_RENDER_HOLD, (const void *)on_hold);
  ghostty_terminal_set(p->terminal, GHOSTTY_TERMINAL_OPT_SIZE, (const void *)on_size);
  ghostty_terminal_set(p->terminal, GHOSTTY_TERMINAL_OPT_SCROLLBACK_MAX_BYTES, &limit);
  return p;
}

/* ---- colors ---- */

static GhosttyColorRgb unrgb(uint32_t v) {
  return (GhosttyColorRgb){ .r = v >> 16, .g = v >> 8, .b = v };
}
PGT_API int pgt_set_colors(PgtTerminal *p, uint32_t fg, uint32_t bg) {
  GhosttyColorRgb f = unrgb(fg), b = unrgb(bg);
  int r = ghostty_terminal_set(p->terminal, GHOSTTY_TERMINAL_OPT_COLOR_FOREGROUND, &f);
  return r ? r : ghostty_terminal_set(p->terminal, GHOSTTY_TERMINAL_OPT_COLOR_BACKGROUND, &b);
}

/* ---- PTY data ---- */

PGT_API void pgt_feed(PgtTerminal *p, const uint8_t *data, uint64_t len) {
  ghostty_terminal_vt_write(p->terminal, data, len);
}

/* Moves up to cap reply bytes into out; answers how many. */
PGT_API int pgt_take_reply(PgtTerminal *p, uint8_t *out, uint32_t cap) {
  size_t n = p->reply_len < cap ? p->reply_len : cap;
  if (n == 0) return 0;
  memcpy(out, p->reply, n);
  memmove(p->reply, p->reply + n, p->reply_len - n);
  p->reply_len -= n;
  return (int)n;
}

PGT_API int pgt_is_held(PgtTerminal *p) { return p->held; }

/* ---- frames ---- */

/* Copies every dirty row to its place in grid (cols * rows * CELL_WORDS words)
 * and its index to dirty_rows (rows words). Cells of more than one codepoint
 * also get a record in clusters: cell index, byte length, UTF-8 padded to 4.
 * Answers the number of dirty rows, or a negative GhosttyResult. When the
 * buffers do not match the terminal's size nothing is consumed and
 * GHOSTTY_OUT_OF_SPACE is answered, with the size in the header. */
PGT_API int pgt_frame(PgtTerminal *p, uint32_t *header, uint32_t *grid, uint32_t grid_words,
                      uint32_t *dirty_rows, uint32_t dirty_cap,
                      uint8_t *clusters, uint32_t clusters_cap) {
  const uint32_t cols = p->cols, height = p->height;
  memset(header, 0, H_COUNT * sizeof(uint32_t));
  header[H_COLS] = cols;
  header[H_ROWS] = height;
  if ((uint64_t)cols * height * CELL_WORDS > grid_words || dirty_cap < height) return GHOSTTY_OUT_OF_SPACE;

  int r = ghostty_render_state_update(p->state, p->terminal);
  if (r) return r;

  GhosttyRenderStateColors colors = GHOSTTY_INIT_SIZED(GhosttyRenderStateColors);
  if ((r = ghostty_render_state_get(p->state, GHOSTTY_RENDER_STATE_DATA_COLORS, &colors))) return r;
  GhosttyRenderStateCursor cursor = GHOSTTY_INIT_SIZED(GhosttyRenderStateCursor);
  if ((r = ghostty_render_state_get(p->state, GHOSTTY_RENDER_STATE_DATA_CURSOR, &cursor))) return r;
  const uint32_t default_fg = rgb(colors.foreground), default_bg = rgb(colors.background);

  header[H_FOREGROUND] = default_fg;
  header[H_BACKGROUND] = default_bg;
  header[H_CURSOR_COLOR] = colors.cursor_has_value ? rgb(colors.cursor) : NO_COLOR;
  header[H_CURSOR_VISIBLE] = cursor.visible && cursor.viewport_has_value;
  if (cursor.viewport_has_value) {
    header[H_CURSOR_X] = cursor.viewport_x;
    header[H_CURSOR_Y] = cursor.viewport_y;
    header[H_CURSOR_WIDE_TAIL] = cursor.wide_tail;
  }
  header[H_CURSOR_STYLE] = cursor.visual_style;
  header[H_CURSOR_BLINKING] = cursor.blinking;
  header[H_BELLS] = p->bells;
  header[H_TITLES] = p->titles;

  GhosttyTerminalScreen screen = GHOSTTY_TERMINAL_SCREEN_PRIMARY;
  ghostty_terminal_get(p->terminal, GHOSTTY_TERMINAL_DATA_ACTIVE_SCREEN, &screen);
  header[H_ALTERNATE] = screen == GHOSTTY_TERMINAL_SCREEN_ALTERNATE;
  bool mouse = false;
  ghostty_terminal_get(p->terminal, GHOSTTY_TERMINAL_DATA_MOUSE_TRACKING, &mouse);
  header[H_MOUSE] = mouse;
  GhosttyTerminalScrollbar bar = {0};
  ghostty_terminal_get(p->terminal, GHOSTTY_TERMINAL_DATA_SCROLLBAR, &bar);
  header[H_SCROLL_TOTAL] = (uint32_t)bar.total;
  header[H_SCROLL_OFFSET] = (uint32_t)bar.offset;
  header[H_SCROLL_LEN] = (uint32_t)bar.len;

  if ((r = ghostty_render_state_get(p->state, GHOSTTY_RENDER_STATE_DATA_ROW_ITERATOR, &p->rows))) return r;

  uint32_t count = 0, pool = 0;
  uint16_t y;
  while (ghostty_render_state_row_iterator_next_dirty(p->rows, &y)) {
    if (y >= height) continue;
    if ((r = ghostty_render_state_row_get(p->rows, GHOSTTY_RENDER_STATE_ROW_DATA_CELLS, &p->cells))) return r;
    dirty_rows[count++] = y;
    uint32_t *out = grid + (size_t)y * cols * CELL_WORDS;
    uint32_t x = 0;
    for (; x < cols && ghostty_render_state_row_cells_next(p->cells); x++, out += CELL_WORDS) {
      GhosttyCell raw = 0;
      uint32_t cp = 0, attrs = 0, fg = default_fg, bg = default_bg;
      GhosttyCellWide wide = GHOSTTY_CELL_WIDE_NARROW;
      GhosttyColorRgb c;
      bool flag = false;
      ghostty_render_state_row_cells_get(p->cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_RAW, &raw);
      ghostty_cell_get(raw, GHOSTTY_CELL_DATA_CODEPOINT, &cp);
      ghostty_cell_get(raw, GHOSTTY_CELL_DATA_WIDE, &wide);
      attrs |= (uint32_t)wide << ATTR_WIDE_SHIFT;
      if (ghostty_render_state_row_cells_get(p->cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_BG_COLOR, &c) == GHOSTTY_SUCCESS) {
        bg = rgb(c); attrs |= ATTR_OWN_BG;
      }
      ghostty_render_state_row_cells_get(p->cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_HAS_STYLING, &flag);
      if (flag) {
        GhosttyStyle style;
        if (ghostty_render_state_row_cells_get(p->cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_FG_COLOR, &c) == GHOSTTY_SUCCESS) fg = rgb(c);
        if (ghostty_render_state_row_cells_get(p->cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_STYLE, &style) == GHOSTTY_SUCCESS) {
          attrs |= style.flags;
          if (style.flags & GHOSTTY_STYLE_FLAG_INVERSE) {
            uint32_t swap = fg; fg = bg; bg = swap; attrs |= ATTR_OWN_BG;
          }
          if (style.flags & GHOSTTY_STYLE_FLAG_FAINT) fg = halfway(fg, bg);
          if (style.flags & GHOSTTY_STYLE_FLAG_INVISIBLE) fg = bg;
        }
      }
      flag = false;
      ghostty_render_state_row_cells_get(p->cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_SELECTED, &flag);
      if (flag) attrs |= ATTR_SELECTED;

      uint32_t len = 0;
      if (cp) ghostty_render_state_row_cells_get(p->cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_LEN, &len);
      if (len > 1 && pool + 8 <= clusters_cap) {
        GhosttyBuffer text = { .ptr = clusters + pool + 8, .cap = clusters_cap - pool - 8 };
        if (ghostty_render_state_row_cells_get(p->cells, GHOSTTY_RENDER_STATE_ROW_CELLS_DATA_GRAPHEMES_UTF8, &text) == GHOSTTY_SUCCESS) {
          uint32_t record[2] = { y * cols + x, (uint32_t)text.len };
          memcpy(clusters + pool, record, sizeof record);
          pool += 8 + (((uint32_t)text.len + 3) & ~3u);
          if (pool > clusters_cap) pool = clusters_cap;
          attrs |= ATTR_CLUSTER;
        }
      }
      out[0] = cp; out[1] = fg; out[2] = bg; out[3] = attrs;
    }
    for (; x < cols; x++, out += CELL_WORDS) { out[0] = 0; out[1] = default_fg; out[2] = default_bg; out[3] = 0; }
  }
  header[H_DIRTY] = count;
  header[H_CLUSTER_BYTES] = pool;
  if ((r = ghostty_render_state_clean(p->state))) return r;
  return (int)count;
}

/* ---- input ---- */

/* Answers the number of bytes to write to the PTY (0: the key sends nothing). */
PGT_API int pgt_key(PgtTerminal *p, int action, int key, uint32_t mods, uint32_t consumed,
                    const char *utf8, uint32_t utf8_len, uint32_t unshifted, uint8_t *out, uint32_t cap) {
  GhosttyString text = { .ptr = (const uint8_t *)utf8, .len = utf8_len };
  size_t n = 0;
  ghostty_key_encoder_set_from_terminal(p->key_encoder, p->terminal);
  ghostty_key_event_set_action(p->key_event, action);
  ghostty_key_event_set_key(p->key_event, key);
  ghostty_key_event_set_mods(p->key_event, mods);
  ghostty_key_event_set_consumed_mods(p->key_event, consumed);
  ghostty_key_event_set_utf8(p->key_event, text);
  ghostty_key_event_set_unshifted_codepoint(p->key_event, unshifted);
  int r = ghostty_key_encoder_encode(p->key_encoder, p->key_event, out, cap, &n);
  /* The event borrows the text, which lives in the image's heap: drop it. */
  ghostty_key_event_set_utf8(p->key_event, (GhosttyString){0});
  return r ? r : (int)n;
}

PGT_API int pgt_mouse(PgtTerminal *p, int action, int button, uint32_t mods, int any_pressed,
                      float x, float y, uint8_t *out, uint32_t cap) {
  size_t n = 0;
  GhosttyMouseEncoderSize size = {
    .size = sizeof size, .screen_width = p->cols * p->cell_w, .screen_height = p->height * p->cell_h,
    .cell_width = p->cell_w, .cell_height = p->cell_h };
  bool pressed = any_pressed, last = true;
  ghostty_mouse_encoder_set_from_terminal(p->mouse_encoder, p->terminal);
  ghostty_mouse_encoder_set(p->mouse_encoder, GHOSTTY_MOUSE_ENCODER_OPT_SIZE, &size);
  ghostty_mouse_encoder_set(p->mouse_encoder, GHOSTTY_MOUSE_ENCODER_OPT_ANY_BUTTON_PRESSED, &pressed);
  ghostty_mouse_encoder_set(p->mouse_encoder, GHOSTTY_MOUSE_ENCODER_OPT_TRACK_LAST_CELL, &last);
  ghostty_mouse_event_set_action(p->mouse_event, action);
  if (button) ghostty_mouse_event_set_button(p->mouse_event, button);
  else ghostty_mouse_event_clear_button(p->mouse_event);
  ghostty_mouse_event_set_mods(p->mouse_event, mods);
  ghostty_mouse_event_set_position(p->mouse_event, (GhosttyMousePosition){ .x = x, .y = y });
  int r = ghostty_mouse_encoder_encode(p->mouse_encoder, p->mouse_event, out, cap, &n);
  return r ? r : (int)n;
}

/* Encodes a paste, bracketed when the program asked for it (mode 2004).
 * out needs len + 12 bytes. */
PGT_API int pgt_paste(PgtTerminal *p, const char *text, uint32_t len, uint8_t *out, uint32_t cap) {
  GhosttyTerminalModeConfig mode = { .mode = GHOSTTY_MODE_BRACKETED_PASTE };
  ghostty_terminal_get(p->terminal, GHOSTTY_TERMINAL_DATA_MODE, &mode);
  char *copy = malloc(len ? len : 1);   /* ghostty_paste_encode edits its input */
  if (!copy) return GHOSTTY_OUT_OF_MEMORY;
  memcpy(copy, text, len);
  size_t n = 0;
  int r = ghostty_paste_encode(copy, len, mode.value, out, cap, &n);
  free(copy);
  return r ? r : (int)n;
}

/* Focus report, only when the program asked for it (mode 1004). */
PGT_API int pgt_focus(PgtTerminal *p, int gained, uint8_t *out, uint32_t cap) {
  GhosttyTerminalModeConfig mode = { .mode = GHOSTTY_MODE_FOCUS_EVENT };
  ghostty_terminal_get(p->terminal, GHOSTTY_TERMINAL_DATA_MODE, &mode);
  if (!mode.value) return 0;
  size_t n = 0;
  int r = ghostty_focus_encode(gained ? GHOSTTY_FOCUS_GAINED : GHOSTTY_FOCUS_LOST, out, cap, &n);
  return r ? r : (int)n;
}

/* ---- viewport and title ---- */

PGT_API int pgt_scroll(PgtTerminal *p, int64_t delta) {
  GhosttyTerminalScrollViewport s = { .tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_DELTA };
  s.value.delta = (intptr_t)delta;
  return ghostty_terminal_scroll_viewport(p->terminal, s);
}
PGT_API int pgt_scroll_to_bottom(PgtTerminal *p) {
  GhosttyTerminalScrollViewport s = { .tag = GHOSTTY_TERMINAL_SCROLL_VIEWPORT_BOTTOM };
  return ghostty_terminal_scroll_viewport(p->terminal, s);
}
PGT_API int pgt_title(PgtTerminal *p, uint8_t *out, uint32_t cap) {
  GhosttyString title = {0};
  if (ghostty_terminal_get(p->terminal, GHOSTTY_TERMINAL_DATA_TITLE, &title) != GHOSTTY_SUCCESS) return 0;
  size_t n = title.len < cap ? title.len : cap;
  memcpy(out, title.ptr, n);
  return (int)n;
}
