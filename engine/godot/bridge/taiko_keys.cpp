/* engine/godot/bridge/taiko_keys.cpp: see taiko_keys.h */
# include <poll.h>
# include <string.h>
# include <sys/eventfd.h>
# include <time.h>
# include <unistd.h>
# include <wayland-client.h>
# include <godot_cpp/classes/global_constants.hpp>
# include <godot_cpp/core/class_db.hpp>

# include "drum_out.h"
# include "taiko_keys.h"

using namespace godot;

/* a compositor stamp further from its arrival than this is another clock */
static const int64_t	STAMP_MAX_US = 100000;
/* a press nobody asked about for this long is dropped */
static const int64_t	STALE_US = 60000;

struct KeyPair
{
	int64_t		key;
	uint32_t	code;
};

/* Godot physical key -> evdev code. A key not listed has no stamp here:
   the caller falls back to the moment Godot delivered it */
static const KeyPair	KEYS[] = {
	{KEY_Q, 16}, {KEY_W, 17}, {KEY_E, 18}, {KEY_R, 19}, {KEY_T, 20},
	{KEY_Y, 21}, {KEY_U, 22}, {KEY_I, 23}, {KEY_O, 24}, {KEY_P, 25},
	{KEY_A, 30}, {KEY_S, 31}, {KEY_D, 32}, {KEY_F, 33}, {KEY_G, 34},
	{KEY_H, 35}, {KEY_J, 36}, {KEY_K, 37}, {KEY_L, 38}, {KEY_Z, 44},
	{KEY_X, 45}, {KEY_C, 46}, {KEY_V, 47}, {KEY_B, 48}, {KEY_N, 49},
	{KEY_M, 50}, {KEY_1, 2}, {KEY_2, 3}, {KEY_3, 4}, {KEY_4, 5},
	{KEY_5, 6}, {KEY_6, 7}, {KEY_7, 8}, {KEY_8, 9}, {KEY_9, 10},
	{KEY_0, 11}, {KEY_MINUS, 12}, {KEY_EQUAL, 13}, {KEY_TAB, 15},
	{KEY_BRACKETLEFT, 26}, {KEY_BRACKETRIGHT, 27}, {KEY_SEMICOLON, 39},
	{KEY_APOSTROPHE, 40}, {KEY_QUOTELEFT, 41}, {KEY_BACKSLASH, 43},
	{KEY_COMMA, 51}, {KEY_PERIOD, 52}, {KEY_SLASH, 53}, {KEY_SPACE, 57},
	{KEY_CAPSLOCK, 58}, {KEY_UP, 103}, {KEY_LEFT, 105}, {KEY_RIGHT, 106},
	{KEY_DOWN, 108}, {KEY_KP_0, 82}, {KEY_KP_1, 79}, {KEY_KP_2, 80},
	{KEY_KP_3, 81}, {KEY_KP_4, 75}, {KEY_KP_5, 76}, {KEY_KP_6, 77},
	{KEY_KP_7, 71}, {KEY_KP_8, 72}, {KEY_KP_9, 73}, {KEY_KP_MULTIPLY, 55},
	{KEY_KP_SUBTRACT, 74}, {KEY_KP_ADD, 78}, {KEY_KP_PERIOD, 83},
	{KEY_KP_DIVIDE, 98}, {KEY_ENTER, 28}, {KEY_KP_ENTER, 96},
};

static int64_t	mono_us(void)
{
	struct timespec	ts;

	clock_gettime(CLOCK_MONOTONIC, &ts);
	return ((int64_t)ts.tv_sec * 1000000 + ts.tv_nsec / 1000);
}

/* ---------- Wayland listeners ---------- */

static void	reg_global(void *self, struct wl_registry *, uint32_t name,
	const char *interface, uint32_t version)
{
	((TaikoKeys *)self)->on_global(name, interface, version);
}

static void	reg_remove(void *, struct wl_registry *, uint32_t)
{
}

static void	seat_caps(void *self, struct wl_seat *, uint32_t caps)
{
	((TaikoKeys *)self)->on_capabilities(caps);
}

static void	seat_name(void *, struct wl_seat *, const char *)
{
}

static void	kb_keymap(void *, struct wl_keyboard *, uint32_t, int32_t fd,
	uint32_t)
{
	close(fd);
}

static void	kb_enter(void *, struct wl_keyboard *, uint32_t,
	struct wl_surface *, struct wl_array *)
{
}

static void	kb_leave(void *, struct wl_keyboard *, uint32_t,
	struct wl_surface *)
{
}

static void	kb_key(void *self, struct wl_keyboard *, uint32_t,
	uint32_t time_ms, uint32_t code, uint32_t key_state)
{
	if (key_state == WL_KEYBOARD_KEY_STATE_PRESSED)
		((TaikoKeys *)self)->on_press(time_ms, code);
}

static void	kb_mods(void *, struct wl_keyboard *, uint32_t, uint32_t,
	uint32_t, uint32_t, uint32_t)
{
}

static void	kb_repeat(void *, struct wl_keyboard *, int32_t, int32_t)
{
}

static const struct wl_registry_listener	REG = {reg_global, reg_remove};
static const struct wl_seat_listener		SEAT = {seat_caps, seat_name};
static const struct wl_keyboard_listener	KEYBOARD = {kb_keymap, kb_enter,
	kb_leave, kb_key, kb_mods, kb_repeat};

/* ---------- the class ---------- */

TaikoKeys::TaikoKeys(void)
{
	pthread_mutex_init(&lock, NULL);
	running = false;
	stop_fd = -1;
	display = NULL;
	wrapper = NULL;
	queue = NULL;
	registry = NULL;
	seat = NULL;
	keyboard = NULL;
	press_count = 0;
	memset(last_us, 0, sizeof(last_us));
	memset(slots, -1, sizeof(slots));
	armed = false;
	last_sounded = false;
}

TaikoKeys::~TaikoKeys(void)
{
	stop();
	pthread_mutex_destroy(&lock);
}

/* false when there is nothing to listen to */
bool	TaikoKeys::start(int64_t display_handle)
{
	if (running || display_handle == 0)
		return (running);
	display = (struct wl_display *)(intptr_t)display_handle;
	queue = wl_display_create_queue(display);
	wrapper = (struct wl_display *)wl_proxy_create_wrapper(display);
	stop_fd = eventfd(0, EFD_CLOEXEC);
	if (queue == NULL || wrapper == NULL || stop_fd < 0)
	{
		stop();
		return (false);
	}
	wl_proxy_set_queue((struct wl_proxy *)wrapper, queue);
	registry = wl_display_get_registry(wrapper);
	wl_registry_add_listener(registry, &REG, this);
	if (pthread_create(&thread, NULL, thread_main, this) != 0)
	{
		stop();
		return (false);
	}
	running = true;
	return (true);
}

/* ends the thread first: after the join nothing else touches the objects */
void	TaikoKeys::stop(void)
{
	uint64_t	one;

	one = 1;
	if (running && write(stop_fd, &one, sizeof(one)) == sizeof(one))
		pthread_join(thread, NULL);
	running = false;
	if (keyboard != NULL)
		wl_keyboard_destroy(keyboard);
	if (seat != NULL)
		wl_seat_destroy(seat);
	if (registry != NULL)
		wl_registry_destroy(registry);
	if (wrapper != NULL)
		wl_proxy_wrapper_destroy(wrapper);
	if (queue != NULL)
		wl_event_queue_destroy(queue);
	if (stop_fd >= 0)
		close(stop_fd);
	keyboard = NULL;
	seat = NULL;
	registry = NULL;
	wrapper = NULL;
	queue = NULL;
	stop_fd = -1;
}

void	*TaikoKeys::thread_main(void *self)
{
	((TaikoKeys *)self)->run();
	return (NULL);
}

void	TaikoKeys::run(void)
{
	struct pollfd	fds[2];

	fds[0].fd = wl_display_get_fd(display);
	fds[0].events = POLLIN;
	fds[1].fd = stop_fd;
	fds[1].events = POLLIN;
	while (true)
	{
		while (wl_display_prepare_read_queue(display, queue) != 0)
			if (wl_display_dispatch_queue_pending(display, queue) < 0)
				return ;
		wl_display_flush(display);
		if (poll(fds, 2, -1) < 0 || (fds[1].revents & POLLIN) != 0)
		{
			wl_display_cancel_read(display);
			if ((fds[1].revents & POLLIN) != 0)
				return ;
			continue ;
		}
		if (wl_display_read_events(display) < 0)
			return ;
		if (wl_display_dispatch_queue_pending(display, queue) < 0)
			return ;
	}
}

void	TaikoKeys::on_global(uint32_t name, const char *interface,
	uint32_t version)
{
	if (seat != NULL || strcmp(interface, wl_seat_interface.name) != 0)
		return ;
	seat = (struct wl_seat *)wl_registry_bind(registry, name,
			&wl_seat_interface, version < 5 ? version : 5);
	wl_seat_add_listener(seat, &SEAT, this);
}

void	TaikoKeys::on_capabilities(uint32_t capabilities)
{
	if ((capabilities & WL_SEAT_CAPABILITY_KEYBOARD) == 0)
	{
		if (keyboard != NULL)
			wl_keyboard_destroy(keyboard);
		keyboard = NULL;
		return ;
	}
	if (keyboard != NULL)
		return ;
	keyboard = wl_seat_get_keyboard(seat);
	wl_keyboard_add_listener(keyboard, &KEYBOARD, this);
}

/* the compositor's stamp is the kernel's, cut to whole milliseconds: half a
   millisecond is added back, never past the arrival. A stamp on some other
   clock is ignored: then the arrival here is the moment */
void	TaikoKeys::on_press(uint32_t time_ms, uint32_t code)
{
	int64_t	now;
	int64_t	late;
	int64_t	at;
	int		slot;

	now = mono_us();
	/* the stamp is 32 bits of milliseconds: compared modulo 2^32 */
	late = (int64_t)(int32_t)((uint32_t)(now / 1000) - time_ms) * 1000
		+ now % 1000;
	at = now;
	if (late >= 0 && late < STAMP_MAX_US)
		at = now - (late > 500 ? late - 500 : 0);
	pthread_mutex_lock(&lock);
	slot = -1;
	if (armed && code < 256)
		slot = slots[code];
	if (slot >= 0)
		drum_out_play(slot);
	if (press_count == TAIKO_KEYS_CAP)
	{
		press_count -= 1;
		memmove(presses, presses + 1, sizeof(presses[0]) * press_count);
	}
	presses[press_count].code = code;
	presses[press_count].pressed_us = at;
	presses[press_count].sounded = slot >= 0;
	press_count += 1;
	pthread_mutex_unlock(&lock);
}

/* how long ago, in usec, the oldest unasked press of this key happened.
   0 when none is known. Takes it, and drops what is too old to matter */
int64_t	TaikoKeys::age(int64_t physical_keycode)
{
	const KeyPair	*pair;
	int64_t			now;
	int64_t			at;
	int				i;
	int				kept;

	pair = NULL;
	for (const KeyPair &p : KEYS)
		if (p.key == physical_keycode)
			pair = &p;
	last_sounded = false;
	if (pair == NULL || !running)
		return (0);
	now = mono_us();
	at = 0;
	kept = 0;
	pthread_mutex_lock(&lock);
	for (i = 0; i < press_count; i += 1)
	{
		const TaikoKeyPress	p = presses[i];

		if (now - p.pressed_us > STALE_US)
			continue ;
		if (p.code == pair->code && p.pressed_us <= last_us[pair->code])
			continue ;
		if (p.code == pair->code && at == 0)
		{
			at = p.pressed_us;
			last_sounded = p.sounded;
			continue ;
		}
		presses[kept] = p;
		kept += 1;
	}
	press_count = kept;
	/* none yet: Godot was first, so its own moment is early enough, and the
	   record still on its way must not be taken for the next press */
	last_us[pair->code] = at != 0 ? at : now;
	pthread_mutex_unlock(&lock);
	return (at != 0 ? now - at : 0);
}

/* whether the press age() last handed out had its sound started here */
bool	TaikoKeys::sounded(void) const
{
	return (last_sounded);
}

/* Godot physical key -> drum_out slot; replaces what was there */
void	TaikoKeys::sounds(const Dictionary &slot_of_key)
{
	const Array	keys = slot_of_key.keys();
	int			i;

	pthread_mutex_lock(&lock);
	memset(slots, -1, sizeof(slots));
	for (i = 0; i < (int)keys.size(); i += 1)
		for (const KeyPair &p : KEYS)
			if (p.key == (int64_t)keys[i])
				slots[p.code] = (int)(int64_t)slot_of_key[keys[i]];
	pthread_mutex_unlock(&lock);
}

void	TaikoKeys::arm(bool on)
{
	pthread_mutex_lock(&lock);
	armed = on;
	pthread_mutex_unlock(&lock);
}

void	TaikoKeys::_bind_methods(void)
{
	ClassDB::bind_method(D_METHOD("start", "display_handle"),
		&TaikoKeys::start);
	ClassDB::bind_method(D_METHOD("stop"), &TaikoKeys::stop);
	ClassDB::bind_method(D_METHOD("age", "physical_keycode"),
		&TaikoKeys::age);
	ClassDB::bind_method(D_METHOD("sounded"), &TaikoKeys::sounded);
	ClassDB::bind_method(D_METHOD("sounds", "slot_of_key"),
		&TaikoKeys::sounds);
	ClassDB::bind_method(D_METHOD("arm", "on"), &TaikoKeys::arm);
}
