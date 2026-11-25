/* engine/godot/bridge/taiko_keys.h: when each key was really pressed.
   Godot hands keys to the game once per main loop, so a key pressed while
   a frame is being drawn arrives late. This class listens to the keyboard
   a second time, on Godot's own Wayland connection but its own queue and
   thread, and keeps the moment of each press. Godot still delivers the
   key; the game asks here when it happened. No game rules. */
#ifndef TAIKO_KEYS_H
# define TAIKO_KEYS_H

# include <pthread.h>
# include <godot_cpp/classes/ref_counted.hpp>
# include <godot_cpp/variant/dictionary.hpp>

struct wl_display;
struct wl_event_queue;
struct wl_registry;
struct wl_seat;
struct wl_keyboard;

namespace godot
{

# define TAIKO_KEYS_CAP 64

/* one press not yet asked for */
struct TaikoKeyPress
{
	uint32_t	code;		/* evdev key code */
	int64_t		pressed_us;	/* CLOCK_MONOTONIC */
	bool		sounded;	/* its drum sound was started here */
};

class TaikoKeys : public RefCounted
{
	GDCLASS(TaikoKeys, RefCounted)

	pthread_t		thread;
	pthread_mutex_t	lock;		/* guards the presses */
	bool			running;
	int				stop_fd;	/* eventfd: written once, to end the thread */
	struct wl_display		*display;
	struct wl_display		*wrapper;
	struct wl_event_queue	*queue;
	struct wl_registry		*registry;
	struct wl_seat			*seat;
	struct wl_keyboard		*keyboard;
	TaikoKeyPress	presses[TAIKO_KEYS_CAP];	/* oldest first */
	int				press_count;
	int64_t			last_us[256];	/* per code: the last press handed out */
	int				slots[256];		/* per code: the drum_out slot, -1 none */
	bool			armed;			/* a press starts its sound */
	bool			last_sounded;	/* of the press age() last handed out */

	void	run(void);

protected:
	static void	_bind_methods(void);

public:
	TaikoKeys(void);
	~TaikoKeys(void);

	bool	start(int64_t display_handle);
	void	stop(void);
	int64_t	age(int64_t physical_keycode);
	bool	sounded(void) const;
	void	sounds(const Dictionary &slot_of_key);
	void	arm(bool on);

	/* called by the Wayland listeners */
	void	on_global(uint32_t name, const char *interface, uint32_t version);
	void	on_capabilities(uint32_t capabilities);
	void	on_press(uint32_t time_ms, uint32_t code);

	static void	*thread_main(void *self);
};

}

#endif
