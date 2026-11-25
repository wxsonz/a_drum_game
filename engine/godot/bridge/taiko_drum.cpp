/* engine/godot/bridge/taiko_drum.cpp: see taiko_drum.h */
# include <stdlib.h>
# include <godot_cpp/core/class_db.hpp>

# include "drum_out.h"
# include "taiko_drum.h"

using namespace godot;

TaikoDrum::TaikoDrum(void)
{
	running = false;
}

TaikoDrum::~TaikoDrum(void)
{
	stop();
}

bool	TaikoDrum::start(int64_t frames)
{
	if (!running)
		running = drum_out_open((int)frames) == 0;
	return (running);
}

void	TaikoDrum::stop(void)
{
	if (running)
		drum_out_close();
	running = false;
}

/* Vector2 is two floats (or doubles, in a double build): copied as floats */
void	TaikoDrum::sample(int64_t slot, const PackedVector2Array &frames)
{
	float	*flat;
	int64_t	i;

	if (!running)
		return ;
	flat = (float *)malloc(sizeof(float) * 2 * (frames.size() + 1));
	if (flat == NULL)
		return ;
	for (i = 0; i < frames.size(); i += 1)
	{
		flat[i * 2] = (float)frames[i].x;
		flat[i * 2 + 1] = (float)frames[i].y;
	}
	drum_out_sample((int)slot, flat, (int)frames.size());
	::free(flat);
}

void	TaikoDrum::gain(double value)
{
	drum_out_gain((float)value);
}

void	TaikoDrum::play(int64_t slot)
{
	if (running)
		drum_out_play((int)slot);
}

void	TaikoDrum::_bind_methods(void)
{
	ClassDB::bind_method(D_METHOD("start", "frames"), &TaikoDrum::start);
	ClassDB::bind_method(D_METHOD("stop"), &TaikoDrum::stop);
	ClassDB::bind_method(D_METHOD("sample", "slot", "frames"),
		&TaikoDrum::sample);
	ClassDB::bind_method(D_METHOD("gain", "value"), &TaikoDrum::gain);
	ClassDB::bind_method(D_METHOD("play", "slot"), &TaikoDrum::play);
}
