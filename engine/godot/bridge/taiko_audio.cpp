/* engine/godot/bridge/taiko_audio.cpp: decode, pyramid, onsets (card
   audio-decode). open() converts its String argument, then touches no
   Godot object until it returns: the decode, the pyramid and the onset
   pass are plain C over malloc'd memory, so it can run inside a
   WorkerThreadPool task. The read accessors return Godot arrays and are
   for the main thread. */
# include "taiko_audio.h"

# include <cmath>
# include <cstdio>
# include <cstdlib>
# include <cstring>

# include "third_party/decoders.h"

using namespace godot;

/* the onset pass, fixed numbers (CONTRACT.md, A6) */
# define FFT_SIZE 1024		/* the STFT window, in samples */
# define FRAMES_PER_S 100	/* the hop is rate / FRAMES_PER_S, i.e. 10 ms */
# define THRESH_FRAMES 20	/* the adaptive window, +-0.2 s around a frame */
# define THRESH_MEDIAN 1.0	/* onset = flux above the local median * this */
# define THRESH_FLOOR 0.1	/* ... plus this share of the global mean */
# define LOCAL_MAX_RADIUS 2	/* a peak beats +-2 neighbouring frames */
# define MIN_GAP_FRAMES 5	/* at least 50 ms between two onsets */
# define SKIP_BINS 2		/* flux skips DC and the first bin */

/* ---- small C helpers ------------------------------------------------ */

/* 1. a whole file into one malloc'd block (plain stdio: open() may run
   off the main thread) */
static unsigned char *read_whole_file(const char *path, size_t *out_len)
{
	FILE *f = fopen(path, "rb");
	unsigned char *buf;
	long len;

	if (f == NULL)
		return (NULL);
	if (fseek(f, 0, SEEK_END) != 0 || (len = ftell(f)) < 0
			|| fseek(f, 0, SEEK_SET) != 0)
	{
		fclose(f);
		return (NULL);
	}
	buf = (unsigned char *)malloc((size_t)len);
	if (buf == NULL)
	{
		fclose(f);
		return (NULL);
	}
	if (fread(buf, 1, (size_t)len, f) != (size_t)len)
	{
		::free(buf);
		fclose(f);
		return (NULL);
	}
	fclose(f);
	*out_len = (size_t)len;
	return (buf);
}

/* 2. an in-place radix-2 FFT over doubles, n a power of two */
static void fft_in_place(double *re, double *im, int n)
{
	int i;
	int j;
	int len;

	for (i = 1, j = 0; i < n; i++)
	{
		int bit = n >> 1;

		for (; (j & bit) != 0; bit >>= 1)
			j ^= bit;
		j ^= bit;
		if (i < j)
		{
			double t = re[i];

			re[i] = re[j];
			re[j] = t;
			t = im[i];
			im[i] = im[j];
			im[j] = t;
		}
	}
	for (len = 2; len <= n; len <<= 1)
	{
		const double ang = -2.0 * M_PI / (double)len;
		const double step_r = cos(ang);
		const double step_i = sin(ang);
		const int half = len / 2;

		for (i = 0; i < n; i += len)
		{
			double cur_r = 1.0;
			double cur_i = 0.0;
			int k;

			for (k = 0; k < half; k++)
			{
				const int a = i + k;
				const int b = a + half;
				const double vr = re[b] * cur_r
					- im[b] * cur_i;
				const double vi = re[b] * cur_i
					+ im[b] * cur_r;

				re[b] = re[a] - vr;
				im[b] = im[a] - vi;
				re[a] += vr;
				im[a] += vi;
				{
					const double next_r = cur_r * step_r
						- cur_i * step_i;

					cur_i = cur_r * step_i
						+ cur_i * step_r;
					cur_r = next_r;
				}
			}
		}
	}
}

/* ---- lifecycle ------------------------------------------------------- */

TaikoAudio::TaikoAudio(void)
{
	mono = NULL;
	sample_count = 0;
	sample_rate = 0;
	level_count = 0;
	pair_counts = NULL;
	level_min = NULL;
	level_max = NULL;
	onset_list = NULL;
	onset_count = 0;
	flux_env = NULL;
	flux_count = 0;
}

TaikoAudio::~TaikoAudio(void)
{
	free_all();
}

void TaikoAudio::free_all(void)
{
	int64_t l;

	::free(mono);
	mono = NULL;
	sample_count = 0;
	sample_rate = 0;
	for (l = 0; l < level_count; l++)
	{
		::free(level_min[l]);
		::free(level_max[l]);
	}
	::free(level_min);
	::free(level_max);
	::free(pair_counts);
	level_min = NULL;
	level_max = NULL;
	pair_counts = NULL;
	level_count = 0;
	::free(onset_list);
	onset_list = NULL;
	onset_count = 0;
	::free(flux_env);
	flux_env = NULL;
	flux_count = 0;
}

/* ---- the min/max pyramid --------------------------------------------- */

/* level 0 pairs cover 2 samples; each level up pairs two pairs below,
   so a pair at level L covers 2^(L + 1) samples of the song */
bool TaikoAudio::build_pyramid(void)
{
	int64_t levels = 1;
	int64_t pairs;
	int64_t l;

	pairs = (sample_count + 1) / 2;
	while (pairs > 1)
	{
		pairs = (pairs + 1) / 2;
		levels++;
	}
	pair_counts = (int64_t *)malloc((size_t)levels
		* sizeof(*pair_counts));
	level_min = (float **)malloc((size_t)levels
		* sizeof(*level_min));
	level_max = (float **)malloc((size_t)levels
		* sizeof(*level_max));
	if (pair_counts == NULL || level_min == NULL || level_max == NULL)
		return (false);
	for (l = 0; l < levels; l++)
	{
		level_min[l] = NULL;
		level_max[l] = NULL;
	}
	/* 1. level 0: the min/max of each pair of neighbouring samples */
	pairs = (sample_count + 1) / 2;
	pair_counts[0] = pairs;
	level_min[0] = (float *)malloc((size_t)pairs * sizeof(float));
	level_max[0] = (float *)malloc((size_t)pairs * sizeof(float));
	if (level_min[0] == NULL || level_max[0] == NULL)
		return (false);
	{
		int64_t i;

		for (i = 0; i < pairs; i++)
		{
			const float a = mono[2 * i];
			const float b = 2 * i + 1 < sample_count
				? mono[2 * i + 1] : a;

			level_min[0][i] = a < b ? a : b;
			level_max[0][i] = a < b ? b : a;
		}
	}
	/* 2. every level up: the min/max of the two pairs below */
	for (l = 1; l < levels; l++)
	{
		int64_t i;

		pairs = (pair_counts[l - 1] + 1) / 2;
		pair_counts[l] = pairs;
		level_min[l] = (float *)malloc((size_t)pairs * sizeof(float));
		level_max[l] = (float *)malloc((size_t)pairs * sizeof(float));
		if (level_min[l] == NULL || level_max[l] == NULL)
			return (false);
		for (i = 0; i < pairs; i++)
		{
			const float lo0 = level_min[l - 1][2 * i];
			const float hi0 = level_max[l - 1][2 * i];
			const float lo1 = 2 * i + 1 < pair_counts[l - 1]
				? level_min[l - 1][2 * i + 1] : lo0;
			const float hi1 = 2 * i + 1 < pair_counts[l - 1]
				? level_max[l - 1][2 * i + 1] : hi0;

			level_min[l][i] = lo0 < lo1 ? lo0 : lo1;
			level_max[l][i] = hi0 < hi1 ? hi1 : hi0;
		}
	}
	level_count = levels;
	return (true);
}

/* ---- the onsets ------------------------------------------------------- */

/* spectral flux with an adaptive threshold (documented in CONTRACT.md,
   A6): STFT magnitudes on a Hann window, half-wave rectified difference
   summed over bins; a frame is an onset when it is a local maximum of
   the flux, above the median of the flux over +-0.2 s plus a tenth of
   the global mean, and at least 50 ms after the previous onset. */
bool TaikoAudio::find_onsets(void)
{
	const int n = FFT_SIZE;
	const int64_t hop = sample_rate / FRAMES_PER_S;
	const int64_t frames = sample_count > 0
		? (sample_count + hop - 1) / hop : 0;
	double *window = (double *)malloc((size_t)n * sizeof(double));
	double *re = (double *)malloc((size_t)n * sizeof(double));
	double *im = (double *)malloc((size_t)n * sizeof(double));
	double *mag = (double *)malloc(((size_t)n / 2 + 1) * sizeof(double));
	double *prev = (double *)malloc(((size_t)n / 2 + 1) * sizeof(double));
	double *flux = (double *)malloc((size_t)frames * sizeof(double));
	int64_t onsets_cap = frames / 4 + 16;
	int64_t t;
	double global_mean = 0.0;
	int64_t last_onset = -MIN_GAP_FRAMES - 1;

	if (hop < 1 || frames == 0)
	{
		::free(window);
		::free(re);
		::free(im);
		::free(mag);
		::free(prev);
		::free(flux);
		return (true);
	}
	if (window == NULL || re == NULL || im == NULL || mag == NULL
			|| prev == NULL || flux == NULL)
	{
		::free(window);
		::free(re);
		::free(im);
		::free(mag);
		::free(prev);
		::free(flux);
		return (false);
	}
	onset_list = (int64_t *)malloc((size_t)onsets_cap
		* sizeof(*onset_list));
	if (onset_list == NULL)
	{
		::free(window);
		::free(re);
		::free(im);
		::free(mag);
		::free(prev);
		::free(flux);
		return (false);
	}
	/* 1. the Hann window */
	for (t = 0; t < n; t++)
		window[t] = 0.5 - 0.5 * cos(2.0 * M_PI * (double)t
			/ (double)n);
	/* 2. the flux of every frame: what the spectrum gained */
	for (t = 0; t < frames; t++)
	{
		int k;
		double sum = 0.0;

		for (k = 0; k < n; k++)
		{
			const int64_t pos = t * hop + k;

			re[k] = pos < sample_count
				? (double)mono[pos] * window[k] : 0.0;
			im[k] = 0.0;
		}
		fft_in_place(re, im, n);
		for (k = 0; k <= n / 2; k++)
		{
			const double m = sqrt(re[k] * re[k] + im[k] * im[k]);

			if (t > 0 && k >= SKIP_BINS && m > prev[k])
				sum += m - prev[k];
			mag[k] = m;
		}
		memcpy(prev, mag, ((size_t)n / 2 + 1) * sizeof(double));
		flux[t] = sum;
		global_mean += sum;
	}
	global_mean /= (double)frames;
	/* 3. peak picking against the adaptive threshold */
	for (t = 0; t < frames; t++)
	{
		const int64_t lo = t - THRESH_FRAMES < 0
			? 0 : t - THRESH_FRAMES;
		const int64_t hi = t + THRESH_FRAMES >= frames
			? frames - 1 : t + THRESH_FRAMES;
		double local_sorted[2 * THRESH_FRAMES + 1];
		double threshold;
		int64_t d;
		int peak = 1;
		int64_t i;
		int64_t j;

		for (d = lo; d <= hi; d++)
			local_sorted[d - lo] = flux[d];
		/* the median of the local window, by insertion: onsets are rare,
		   so the median resists a window full of attacks (the mean does
		   not) */
		for (i = 1; i <= hi - lo; i++)
		{
			const double v = local_sorted[i];

			for (j = i - 1; j >= 0 && local_sorted[j] > v; j--)
				local_sorted[j + 1] = local_sorted[j];
			local_sorted[j + 1] = v;
		}
		threshold = local_sorted[(hi - lo) / 2] * THRESH_MEDIAN
			+ global_mean * THRESH_FLOOR;
		if (flux[t] <= threshold)
			continue;
		for (d = -LOCAL_MAX_RADIUS; d <= LOCAL_MAX_RADIUS; d++)
		{
			if (d == 0 || t + d < 0 || t + d >= frames)
				continue;
			if (flux[t + d] > flux[t])
			{
				peak = 0;
				break;
			}
		}
		if (!peak || t - last_onset < MIN_GAP_FRAMES)
			continue;
		if (onset_count == onsets_cap)
		{
			int64_t *grown;

			onsets_cap = onsets_cap * 2 + 16;
			grown = (int64_t *)realloc(onset_list,
				(size_t)onsets_cap * sizeof(*grown));
			if (grown == NULL)
			{
				::free(window);
				::free(re);
				::free(im);
				::free(mag);
				::free(prev);
				::free(flux);
				return (false);
			}
			onset_list = grown;
		}
		onset_list[onset_count] = t * hop + FFT_SIZE / 2;
		onset_count++;
		last_onset = t;
	}
	flux_env = (float *)malloc((size_t)frames * sizeof(float));
	if (flux_env != NULL)
	{
		for (t = 0; t < frames; t++)
			flux_env[t] = (float)flux[t];
		flux_count = frames;
	}
	::free(window);
	::free(re);
	::free(im);
	::free(mag);
	::free(prev);
	::free(flux);
	return (true);
}

/* ---- open and the accessors ------------------------------------------- */

bool TaikoAudio::open(const String &path)
{
	const CharString path_text = path.utf8();
	unsigned char *bytes;
	size_t len = 0;
	float *decoded = NULL;
	size_t decoded_count = 0;
	int decoded_rate = 0;
	char err[256];
	int fmt;

	last_error = String();
	free_all();
	/* 1. the whole file (plain stdio: no Godot object here) */
	bytes = read_whole_file(path_text.get_data(), &len);
	if (bytes == NULL)
	{
		last_error = String("cannot read file: ") + path;
		return (false);
	}
	/* 2. what the bytes are, then decode to mono float32 */
	fmt = tp_sniff(bytes, len);
	if (fmt < 0)
	{
		::free(bytes);
		last_error = String("unknown audio format: ") + path;
		return (false);
	}
	if (tp_decode(bytes, len, (e_tp_format)fmt, &decoded,
			&decoded_count, &decoded_rate, err, sizeof(err)) != 0)
	{
		::free(bytes);
		last_error = String(err);
		return (false);
	}
	::free(bytes);
	mono = decoded;
	sample_count = (int64_t)decoded_count;
	sample_rate = decoded_rate;
	/* 3. the pyramid and the onsets, both plain C over the samples */
	if (!build_pyramid() || !find_onsets())
	{
		free_all();
		last_error = String("out of memory");
		return (false);
	}
	return (true);
}

String TaikoAudio::error(void) const
{
	return (last_error);
}

int64_t TaikoAudio::rate(void) const
{
	return (sample_rate);
}

int64_t TaikoAudio::length(void) const
{
	return (sample_count);
}

PackedFloat32Array TaikoAudio::samples(int64_t from, int64_t count) const
{
	PackedFloat32Array out;

	if (mono == NULL || from < 0)
		return (out);
	if (from >= sample_count || count <= 0)
		return (out);
	if (count > sample_count - from)
		count = sample_count - from;
	out.resize(count);
	memcpy(out.ptrw(), mono + from, (size_t)count * sizeof(float));
	return (out);
}

PackedFloat32Array TaikoAudio::peaks(int64_t level, int64_t from,
		int64_t count) const
{
	PackedFloat32Array out;
	const float *mins;
	const float *maxs;
	int64_t pairs;
	int64_t i;

	if (level < 0 || level >= level_count || from < 0)
		return (out);
	pairs = pair_counts[level];
	if (from >= pairs || count <= 0)
		return (out);
	if (count > pairs - from)
		count = pairs - from;
	mins = level_min[level];
	maxs = level_max[level];
	out.resize(count * 2);
	for (i = 0; i < count; i++)
	{
		out.ptrw()[2 * i] = mins[from + i];
		out.ptrw()[2 * i + 1] = maxs[from + i];
	}
	return (out);
}

PackedInt64Array TaikoAudio::onsets(void) const
{
	PackedInt64Array out;

	if (onset_list == NULL || onset_count == 0)
		return (out);
	out.resize(onset_count);
	memcpy(out.ptrw(), onset_list, (size_t)onset_count
		* sizeof(int64_t));
	return (out);
}

PackedFloat32Array TaikoAudio::flux(void) const
{
	PackedFloat32Array out;

	if (flux_env == NULL || flux_count == 0)
		return (out);
	out.resize(flux_count);
	memcpy(out.ptrw(), flux_env, (size_t)flux_count
		* sizeof(float));
	return (out);
}

void TaikoAudio::_bind_methods(void)
{
	ClassDB::bind_method(D_METHOD("open", "path"), &TaikoAudio::open);
	ClassDB::bind_method(D_METHOD("error"), &TaikoAudio::error);
	ClassDB::bind_method(D_METHOD("rate"), &TaikoAudio::rate);
	ClassDB::bind_method(D_METHOD("length"), &TaikoAudio::length);
	ClassDB::bind_method(D_METHOD("samples", "from", "count"),
		&TaikoAudio::samples);
	ClassDB::bind_method(D_METHOD("peaks", "level", "from", "count"),
		&TaikoAudio::peaks);
	ClassDB::bind_method(D_METHOD("onsets"), &TaikoAudio::onsets);
	ClassDB::bind_method(D_METHOD("flux"), &TaikoAudio::flux);
}
