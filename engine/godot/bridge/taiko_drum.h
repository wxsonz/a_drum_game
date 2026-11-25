/* engine/godot/bridge/taiko_drum.h: the drum's own sound output (drum_out.h)
   as a Godot class. No game rules. */
#ifndef TAIKO_DRUM_H
# define TAIKO_DRUM_H

# include <godot_cpp/classes/ref_counted.hpp>
# include <godot_cpp/variant/packed_vector2_array.hpp>

namespace godot
{

class TaikoDrum : public RefCounted
{
	GDCLASS(TaikoDrum, RefCounted)

	bool	running;

protected:
	static void	_bind_methods(void);

public:
	TaikoDrum(void);
	~TaikoDrum(void);

	bool	start(int64_t frames);
	void	stop(void);
	void	sample(int64_t slot, const PackedVector2Array &frames);
	void	gain(double value);
	void	play(int64_t slot);
};

}

#endif
