// Types keys into a Wayland session (sway/wlroots) through the virtual-keyboard protocol,
// for driving the game in the test desktop. Reads a script on stdin, one command per line:
//   tap KEY [HOLD_MS]   down KEY   up KEY   sleep MS
//   every MS N KEY...   N taps on an exact schedule (absolute clock, no drift), cycling KEYs
//   move X Y   pointer to X,Y (pixels of a 1600x900 output; VKEY_W/VKEY_H to change)
//   click [left|right]   wheel N   (N notches, positive = down)
//   type WORD   lowercase letters, digits and space ('_' types a space)
// KEY: d f j k space esc enter up down left right f1..f12, or a number (evdev code).
// Each key-down is logged to stderr as "down KEY <CLOCK_REALTIME seconds>" for timing checks.
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include <sys/mman.h>
#include <wayland-client.h>
#include "virtual-keyboard-unstable-v1-client-protocol.h"
#include "wlr-virtual-pointer-unstable-v1-client-protocol.h"

static struct wl_seat *seat;
static struct zwp_virtual_keyboard_manager_v1 *mgr;
static struct zwp_virtual_keyboard_v1 *kb;
static struct zwlr_virtual_pointer_manager_v1 *pmgr;
static struct zwlr_virtual_pointer_v1 *ptr;
static struct wl_display *dpy;

static void global(void *d, struct wl_registry *r, uint32_t name, const char *iface, uint32_t ver) {
  if (!strcmp(iface, wl_seat_interface.name) && !seat) seat = wl_registry_bind(r, name, &wl_seat_interface, 1);
  if (!strcmp(iface, zwp_virtual_keyboard_manager_v1_interface.name)) mgr = wl_registry_bind(r, name, &zwp_virtual_keyboard_manager_v1_interface, 1);
  if (!strcmp(iface, zwlr_virtual_pointer_manager_v1_interface.name)) pmgr = wl_registry_bind(r, name, &zwlr_virtual_pointer_manager_v1_interface, 1);
}
static void global_remove(void *d, struct wl_registry *r, uint32_t name) {}
static const struct wl_registry_listener reg = { global, global_remove };

static const struct { const char *name; int code; } KEYS[] = {
  {"esc", 1}, {"enter", 28}, {"space", 57}, {"d", 32}, {"f", 33}, {"j", 36}, {"k", 37}, {"a", 30}, {"s", 31},
  {"up", 103}, {"down", 108}, {"left", 105}, {"right", 106}, {"tab", 15}, {"backspace", 14}, {"slash", 53},
  {"f1", 59}, {"f2", 60}, {"f3", 61}, {"f4", 62}, {"f5", 63}, {"f6", 64}, {"f7", 65}, {"f8", 66}, {"f9", 67}, {"f10", 68}, {"f11", 87}, {"f12", 88},
};
static int letter_code(char c) {
  static const char *row1 = "qwertyuiop", *row2 = "asdfghjkl", *row3 = "zxcvbnm";
  const char *p;
  if ((p = strchr(row1, c))) return 16 + (p - row1);
  if ((p = strchr(row2, c))) return 30 + (p - row2);
  if ((p = strchr(row3, c))) return 44 + (p - row3);
  if (c >= '1' && c <= '9') return 2 + (c - '1');
  if (c == '0') return 11;
  if (c == '_' || c == ' ') return 57;
  return 0;
}
static int code_of(const char *k) {
  for (size_t i = 0; i < sizeof KEYS / sizeof *KEYS; i++) if (!strcmp(KEYS[i].name, k)) return KEYS[i].code;
  return atoi(k);
}
static uint32_t ms_now(void) { struct timespec t; clock_gettime(CLOCK_MONOTONIC, &t); return t.tv_sec * 1000 + t.tv_nsec / 1000000; }
static double real_now(void) { struct timespec t; clock_gettime(CLOCK_REALTIME, &t); return t.tv_sec + t.tv_nsec / 1e9; }
static void key(int code, int down, const char *name) {
  zwp_virtual_keyboard_v1_key(kb, ms_now(), code, down);
  wl_display_flush(dpy);
  if (down) fprintf(stderr, "down %s %.6f\n", name, real_now());
}
static void sleep_ms(double ms) { struct timespec t = { (time_t)(ms / 1000), (long)((ms - (time_t)(ms / 1000) * 1000) * 1e6) }; nanosleep(&t, NULL); }

int main(void) {
  dpy = wl_display_connect(NULL);
  if (!dpy) { fprintf(stderr, "vkey: no wayland display (set WAYLAND_DISPLAY)\n"); return 1; }
  struct wl_registry *r = wl_display_get_registry(dpy);
  wl_registry_add_listener(r, &reg, NULL);
  wl_display_roundtrip(dpy);
  if (!seat || !mgr) { fprintf(stderr, "vkey: compositor lacks a seat or virtual-keyboard support\n"); return 1; }
  kb = zwp_virtual_keyboard_manager_v1_create_virtual_keyboard(mgr, seat);
  if (pmgr) ptr = zwlr_virtual_pointer_manager_v1_create_virtual_pointer(pmgr, seat);
  unsigned out_w = getenv("VKEY_W") ? atoi(getenv("VKEY_W")) : 1600, out_h = getenv("VKEY_H") ? atoi(getenv("VKEY_H")) : 900;

  // keymap: compiled US layout from xkbcommon, passed through a memfd
  FILE *p = popen("xkbcli compile-keymap --layout us", "r");
  char *map = NULL; size_t len = 0;
  FILE *mem = open_memstream(&map, &len);
  char buf[4096]; size_t n;
  while ((n = fread(buf, 1, sizeof buf, p)) > 0) fwrite(buf, 1, n, mem);
  pclose(p); fclose(mem);
  int fd = memfd_create("keymap", 0);
  if (write(fd, map, len + 1) < 0) return 1;  // include the NUL
  zwp_virtual_keyboard_v1_keymap(kb, WL_KEYBOARD_KEYMAP_FORMAT_XKB_V1, fd, len + 1);
  wl_display_roundtrip(dpy);

  char line[512];
  while (fgets(line, sizeof line, stdin)) {
    char cmd[32] = "", a[64] = "", b[64] = "";
    int got = sscanf(line, "%31s %63s %63s", cmd, a, b);
    if (got < 1 || cmd[0] == '#') continue;
    if (!strcmp(cmd, "tap")) { key(code_of(a), 1, a); sleep_ms(got > 2 ? atof(b) : 30); key(code_of(a), 0, a); }
    else if (!strcmp(cmd, "down")) key(code_of(a), 1, a);
    else if (!strcmp(cmd, "up")) key(code_of(a), 0, a);
    else if (!strcmp(cmd, "sleep")) sleep_ms(atof(a));
    else if (!strcmp(cmd, "type")) {
      for (const char *c = a; *c; c++) {
        int code = letter_code(*c);
        if (!code) continue;
        char nm[2] = {*c, 0};
        key(code, 1, nm); sleep_ms(20); key(code, 0, nm); sleep_ms(20);
      }
    }
    else if (!strcmp(cmd, "move") && ptr) { zwlr_virtual_pointer_v1_motion_absolute(ptr, ms_now(), atoi(a), atoi(b), out_w, out_h); zwlr_virtual_pointer_v1_frame(ptr); }
    else if (!strcmp(cmd, "click") && ptr) {
      int btn = !strcmp(a, "right") ? 0x111 : 0x110;  // BTN_RIGHT / BTN_LEFT
      zwlr_virtual_pointer_v1_button(ptr, ms_now(), btn, 1); zwlr_virtual_pointer_v1_frame(ptr); wl_display_flush(dpy);
      sleep_ms(40);
      zwlr_virtual_pointer_v1_button(ptr, ms_now(), btn, 0); zwlr_virtual_pointer_v1_frame(ptr);
    }
    else if (!strcmp(cmd, "wheel") && ptr) {
      int n = atoi(a), step = n > 0 ? 1 : -1;
      for (int i = 0; i != n; i += step) {
        zwlr_virtual_pointer_v1_axis_source(ptr, WL_POINTER_AXIS_SOURCE_WHEEL);
        zwlr_virtual_pointer_v1_axis_discrete(ptr, ms_now(), WL_POINTER_AXIS_VERTICAL_SCROLL, wl_fixed_from_int(15 * step), step);
        zwlr_virtual_pointer_v1_frame(ptr); wl_display_flush(dpy); sleep_ms(60);
      }
    }
    else if (!strcmp(cmd, "every")) {
      double period = atof(a); int count = atoi(b);
      char *keys[16]; int nk = 0;
      char *rest = line; for (int i = 0; i < 3; i++) { rest += strspn(rest, " \t"); rest += strcspn(rest, " \t\n"); }
      for (char *tok = strtok(rest, " \t\n"); tok && nk < 16; tok = strtok(NULL, " \t\n")) keys[nk++] = tok;
      if (!nk) continue;
      struct timespec t0; clock_gettime(CLOCK_MONOTONIC, &t0);
      for (int i = 0; i < count; i++) {
        double at = i * period; struct timespec t = t0;
        t.tv_sec += (time_t)(at / 1000); t.tv_nsec += (long)((at - (time_t)(at / 1000) * 1000) * 1e6);
        if (t.tv_nsec >= 1000000000) { t.tv_sec++; t.tv_nsec -= 1000000000; }
        clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &t, NULL);
        const char *k = keys[i % nk];
        key(code_of(k), 1, k); sleep_ms(15); key(code_of(k), 0, k);
      }
    }
    wl_display_flush(dpy);
  }
  wl_display_roundtrip(dpy);
  zwp_virtual_keyboard_v1_destroy(kb);
  wl_display_disconnect(dpy);
  return 0;
}
