/* On-screen tracer for the first seconds of XNU. Built by ../trace-macos-kernel.py, stored behind the disk image in RAM.
 * Runs with the MMU on, at its physical address, through page tables of its own (see trampoline() in the Python file).
 * It draws each traced call of the boot functions, and the text of panic(). It never touches storage. */
typedef unsigned long long u64;
typedef unsigned int u32;
typedef unsigned char u8;
#include "font.h"

#ifndef HOST
#define FB     ((volatile u32 *)0xD5100000UL)
#define TABLE  ((const struct table *)TABLE_PA)
#define STATE  ((struct state *)STATE_PA)
#endif
#define FW 2944
#define FH 1840
#define SCALE 2
#define CW (8 * SCALE)
#define CH (16 * SCALE)
#define COLS (FW / CW)        /* 184 */
#define ROWS (FH / CH)        /* 57 */
#define STATUS 11             /* below the three bars */
#define TOP 12
#define PANES 3
#define PANE_W (COLS / PANES)
#define PANIC 0xFFF0
#define PANIC_VA_LIST 0xFFF1

struct table { u32 magic, count; struct { u64 target; u32 name, caller; } e[]; };   /* offsets from the table start */
struct state { u32 total, line, last, runs; u8 seen[4096]; };

#ifndef HOST
/* The compiler may call these for structure copies. */
void *memcpy (void *d, const void *s, unsigned long n) { volatile u8 *a = d; const u8 *b = s; while (n--) { *a++ = *b++; } return d; }
void *memset (void *d, int c, unsigned long n) { volatile u8 *a = d; while (n--) { *a++ = (u8)c; } return d; }
#endif

static void clean (volatile void *p, u64 n)
{
#ifndef HOST
  for (u64 a = (u64)p & ~63UL; a < (u64)p + n; a += 64) { __asm__ volatile ("dc civac, %0" :: "r" (a)); }
#endif
}

static void glyph (u32 col, u32 row, u8 c, u32 color)
{
  if (col >= COLS || row >= ROWS) { return; }
  if (c < 32 || c > 126) { c = '?'; }
  for (u32 y = 0; y < CH; y++) {
    volatile u32 *p = FB + (u64)(row * CH + y) * FW + col * CW;
    u8 bits = font[c - 32][y / SCALE];
    for (u32 x = 0; x < CW; x++) { p[x] = (bits >> (7 - x / SCALE)) & 1 ? color : 0xFF000000; }
    clean (p, CW * 4);
  }
}

static void blank (u32 col, u32 row, u32 n) { while (n--) { glyph (col++, row, ' ', 0); } }

struct out { u32 left, col, row, right, color; };

static void put (struct out *o, u8 c)
{
  if (c == '\n' || o->col >= o->right) { o->col = o->left; o->row++; if (c == '\n') { return; } }
  if (o->row < ROWS) { glyph (o->col, o->row, c, o->color); }
  o->col++;
}

static void text (struct out *o, const char *s) { while (*s) { put (o, (u8)*s++); } }

static void number (struct out *o, u64 v, u32 base, int width, u8 pad, int sign)
{
  u8 b[24]; int n = 0;
  if (sign && (long long)v < 0) { put (o, '-'); v = -v; }
  do { u32 d = v % base; b[n++] = d < 10 ? '0' + d : 'a' + d - 10; v /= base; } while (v);
  while (width-- > n) { put (o, pad); }
  while (n) { put (o, b[--n]); }
}

static void hex (struct out *o, const char *name, u64 v) { text (o, name); number (o, v, 16, 0, '0', 0); }

/* Is this kernel address readable? Never fault inside the tracer. */
static int readable (u64 a)
{
#ifdef HOST
  return a > 4096;
#else
  u64 par;
  if ((a >> 47) != 0x1FFFF) { return 0; }
  __asm__ volatile ("at s1e1r, %1\n isb\n mrs %0, par_el1" : "=r" (par) : "r" (a));
  return !(par & 1) && (par >> 56) != 0;      /* mapped, and not device memory */
#endif
}

static void kstring (struct out *o, u64 a, int max)
{
  if (!readable (a)) { text (o, "<0x"); number (o, a, 16, 0, '0', 0); put (o, '>'); return; }
  for (int i = 0; i < max && ((a & 4095) || readable (a)); i++, a++) {
    u8 c = *(const u8 *)a;
    if (!c) { return; }
    put (o, c == '\t' ? ' ' : c);
  }
}

/* Darwin arm64: every variadic argument is one 8-byte stack slot. */
static void format (struct out *o, u64 fmt, u64 args)
{
  if (!readable (fmt)) { hex (o, "no text, format=0x", fmt); return; }
  for (int left = 1500; left-- > 0; fmt++) {
    if (!readable (fmt)) { return; }
    u8 c = *(const u8 *)fmt;
    if (!c) { return; }
    if (c != '%') { put (o, c == '\t' ? ' ' : c); continue; }
    u8 pad = ' '; int width = 0, wide = 0, prec = 900;
    for (c = *(const u8 *)++fmt; c == '-' || c == '#' || c == '+' || c == ' ' || c == '0'; c = *(const u8 *)++fmt) { if (c == '0') { pad = '0'; } }
    for (; (c >= '0' && c <= '9') || c == '.' || c == '*'; c = *(const u8 *)++fmt) {
      if (c == '*') { if (readable (args)) { prec = (int)*(const u64 *)args; } args += 8; }
      else if (c == '.') { if (fmt && ((const u8 *)fmt)[1] != '*') { prec = 900; } }
      else { width = width * 10 + c - '0'; if (width > 40) { width = 40; } }
    }
    for (; c == 'l' || c == 'z' || c == 'h' || c == 'j' || c == 't' || c == 'q'; c = *(const u8 *)++fmt) { if (c != 'h') { wide = 1; } }
    if (!c) { return; }
    if (c == '%') { put (o, c); continue; }
    u64 v = readable (args) ? *(const u64 *)args : 0;
    args += 8;
    if (c == 's') { kstring (o, v, prec); }
    else if (c == 'c') { put (o, (u8)v); }
    else if (c == 'p') { text (o, "0x"); number (o, v, 16, 0, '0', 0); }
    else if (c == 'd' || c == 'i') { number (o, wide ? v : (u64)(long long)(int)v, 10, width, pad, 1); }
    else { number (o, wide ? v : (u32)v, c == 'x' || c == 'X' ? 16 : c == 'o' ? 8 : 10, width, pad, 0); }
  }
}

#ifdef HOST
#define SYSREG(n) 0x1234UL
#else
#define SYSREG(n) ({ u64 v_; __asm__ volatile ("mrs %0, " #n : "=r" (v_)); v_; })
#endif

/* f: x0..x17 at 0..17, x29 at 20, x30 at 21, the kernel's stack pointer at entry = f + 38 words. Returns where to go on. */
__attribute__ ((section (".text.first"))) u64 trace_main (u64 *f)
{
  struct state *s = STATE;
  const struct table *t = TABLE;
  u32 id = (u32)f[16] & 0xFFFF;

  if (id >= PANIC) {
    u64 args = (u64)(f + 38);
    struct out o = { 0, 0, ROWS - 20, COLS, 0xFFFFFF00 };
    if (id == PANIC_VA_LIST) { args = readable (f[1]) ? *(const u64 *)f[1] : 0; }
    for (u32 r = ROWS - 21; r < ROWS; r++) { blank (0, r, COLS); }
    text (&o, "XNU PANIC: ");
    format (&o, f[0], args);
    o.color = 0xFF00FFFF;
    hex (&o, "\nesr=0x", SYSREG (esr_el1)); hex (&o, " far=0x", SYSREG (far_el1)); hex (&o, " elr=0x", SYSREG (elr_el1));
    text (&o, "\ncalled from:");
    u64 lr = f[21], fp = f[20];
    for (int i = 0; i < 16; i++) {
      hex (&o, " ", (lr & 0x3FFFFFFFFFUL) | 0xFFFFFFC000000000UL);
      if ((fp & 15) || !readable (fp)) { break; }
      lr = ((const u64 *)fp)[1]; fp = ((const u64 *)fp)[0];
      if (!lr) { break; }
    }
#ifdef HOST
    return 0;
#else
    for (;;) { __asm__ volatile ("wfe"); }
#endif
  }

  /* Keep this short: XNU panics if preemption stays off for more than 5 ms, and one character costs about 25 us.
   * A call that was seen before only updates its number at the top; a new one also gets a line in the list. */
  const char *base = (const char *)t;
  s->total++;
  struct out o = { 0, 0, STATUS, COLS, 0xFF00FF00 };
  if (s->total == 1) { text (&o, "LAST CALL "); }
  o.col = 10;
  number (&o, id, 10, 3, ' ', 0);
  u32 slot = id < sizeof (s->seen) ? id : 0;
  if (!s->seen[slot]) {
    s->seen[slot] = 1;
    u32 lines = ROWS - 1 - TOP, at = s->line++ % (lines * PANES);
    u32 col = (at / lines) * PANE_W, row = TOP + at % lines, i = 0;
    struct out l = { col, col, row, col + PANE_W - 1, 0xFFFFFFFF };
    number (&l, id, 10, 3, ' ', 0); put (&l, ' ');
    const char *n = base + t->e[id].name;
    for (; n[i] && i < 30; i++) { put (&l, n[i]); }
    if (s->line > lines * PANES) { for (; i < 30; i++) { put (&l, ' '); } }
  }
#ifndef HOST
  __asm__ volatile ("dsb sy");
#endif
  return t->e[id].target;
}
