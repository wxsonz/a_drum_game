/* engine/godot/bridge/taiko_audio.h: whole-song audio for the chart
   maker's TIMING mode (card audio-decode). Decodes a file to mono
   float32 with the vendored decoders, builds a min/max pyramid so any
   zoom draws cheap, and finds drum onsets. No game rules, no math that
   Godot could do instead: only what needs the PCM. */
#ifndef TAIKO_AUDIO_H
# define TAIKO_AUDIO_H

# include <godot_cpp/classes/audio_stream_wav.hpp>
# include <godot_cpp/classes/ref_counted.hpp>
# include <godot_cpp/variant/dictionary.hpp>
# include <godot_cpp/variant/packed_float32_array.hpp>
# include <godot_cpp/variant/packed_float64_array.hpp>
# include <godot_cpp/variant/packed_int64_array.hpp>
# include <godot_cpp/variant/string.hpp>

namespace godot
{

class TaikoAudio : public RefCounted
{
	GDCLASS(TaikoAudio, RefCounted)

	float	*mono;		/* the decoded samples, one song at a time */
	int64_t	sample_count;	/* mono samples */
	int64_t	sample_rate;	/* the file's own rate */
	int64_t	level_count;	/* pyramid levels: level 0 pairs cover
				   2^0 * 2 = 2 samples, each level up pairs
				   two pairs of the level below */
	int64_t	*pair_counts;	/* min/max pairs per level */
	float	**level_min;	/* per level, one min per pair */
	float	**level_max;	/* per level, one max per pair */
	int64_t	*onset_list;	/* sample positions of hits */
	int64_t	onset_count;
	float	*flux_env;	/* spectral flux envelope (100 fps) */
	int64_t	flux_count;
	String	last_error;

	void		free_all(void);
	bool		build_pyramid(void);
	bool		find_onsets(void);

protected:
	static void	_bind_methods(void);

public:
	TaikoAudio(void);
	~TaikoAudio(void);

	bool			open(const String &path);
	String			error(void) const;
	int64_t			rate(void) const;
	int64_t			length(void) const;
	PackedFloat32Array	samples(int64_t from, int64_t count) const;
	PackedFloat32Array	peaks(int64_t level, int64_t from,
					int64_t count) const;
	PackedInt64Array	onsets(void) const;
	PackedFloat32Array	flux(void) const;
	Dictionary			drift_fit(const PackedFloat64Array &pts_t,
							const PackedFloat64Array &pts_q) const;
	static Dictionary	drift_trend(const PackedFloat64Array &pts_t,
							const PackedFloat64Array &pts_q,
							const PackedInt64Array &onsets,
							double rate);
	static Ref<AudioStreamWAV>	stretch(const String &path, double rate);
};

}

#endif
