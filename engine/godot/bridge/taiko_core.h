/* engine/godot/bridge/taiko_core.h: the one class that talks to the core
   (ENGINE-10). Copies commands in and view arrays out. No game rules. */
#ifndef TAIKO_CORE_H
# define TAIKO_CORE_H

# include <godot_cpp/classes/ref_counted.hpp>
# include <godot_cpp/variant/array.hpp>
# include <godot_cpp/variant/dictionary.hpp>
# include <godot_cpp/variant/string.hpp>

# include "core.h"

namespace godot
{

class TaikoCore : public RefCounted
{
	GDCLASS(TaikoCore, RefCounted)

	void	*memory;	/* the block core_init wrote into */
	t_state	*core_state;	/* NULL until open() succeeds */
	void	*log;		/* FILE *: the replay log, or NULL */
	int64_t	ticks;		/* core_tick calls so far, for the log */
	char	*file_bytes[4];	/* the files, kept alive for the core */
	size_t	file_lens[4];

	void		reset(void);
	bool		open_log(const String &log_dir, const String &chart_path);
	void		log_line(const char *format, ...) const;

protected:
	static void	_bind_methods(void);

public:
	TaikoCore(void);
	~TaikoCore(void);

	String		open(const Dictionary &files, const String &chart_path,
				const String &log_dir);
	void		start(const String &course, int64_t from, int64_t to,
				double speed, int64_t offset_ms,
				double extra_lead_s, bool alternate,
				bool autoplay, double from_s = 0.0, double to_s = 0.0);
	void		stop(void);
	void		time(double audio_s);
	void		hit(int64_t color, int64_t hand, double audio_s);
	void		tick(void);
	Dictionary	state(void) const;
	Dictionary	notes(void) const;
	Dictionary	bars(void) const;
	Array		events(void) const;
	Dictionary	marks(int64_t from) const;
	Dictionary	result(void) const;
};

}

#endif
