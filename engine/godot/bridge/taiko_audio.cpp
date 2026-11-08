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

struct s_drift_input
{
	const double	*pts_t;
	const double	*pts_q;
	int64_t			pts_count;
	const int64_t	*onset_list;
	int64_t			onset_count;
	double			rate;
};

static Dictionary run_drift_trend(const s_drift_input &in)
{
	Dictionary out;

	out["a"] = 0.0;
	out["slope"] = 0.0;
	if (in.pts_count == 0 || in.onset_count == 0 || in.rate <= 0.0
			|| in.pts_t == NULL || in.pts_q == NULL
			|| in.onset_list == NULL)
		return (out);

	double *os = (double *)malloc((size_t)in.onset_count * sizeof(double));
	if (os == NULL)
		return (out);
	for (int64_t i = 0; i < in.onset_count; i++)
		os[i] = (double)in.onset_list[i] / in.rate;

	double length_s = os[in.onset_count - 1] + 1.0;
	double bin_scale = 50.0;
	int64_t n_bins = (int64_t)(length_s * bin_scale) + 2;
	int64_t *bin_idx = (int64_t *)malloc((size_t)n_bins * sizeof(int64_t));
	if (bin_idx == NULL)
	{
		::free(os);
		return (out);
	}
	int64_t cur = 0;
	for (int64_t b = 0; b < n_bins; b++)
	{
		double t = (double)b / bin_scale;
		while (cur < in.onset_count && os[cur] < t)
			cur++;
		bin_idx[b] = cur;
	}

	int64_t step_n = in.pts_count / 100;
	if (step_n < 1)
		step_n = 1;
	int64_t M = (in.pts_count + step_n - 1) / step_n;
	double *sq = (double *)malloc((size_t)M * sizeof(double));
	double *st = (double *)malloc((size_t)M * sizeof(double));
	if (sq == NULL || st == NULL)
	{
		::free(os);
		::free(bin_idx);
		if (sq != NULL) ::free(sq);
		if (st != NULL) ::free(st);
		return (out);
	}
	int64_t m_idx = 0;
	for (int64_t i = 0; i < in.pts_count; i += step_n)
	{
		sq[m_idx] = in.pts_q[i];
		st[m_idx] = in.pts_t[i];
		m_idx++;
	}
	M = m_idx;

	double best_a = 0.0;
	double best_slope = 0.0;
	double best_score = -1.0;

	for (int a_i = -40; a_i <= 40; a_i++)
	{
		double ca = (double)a_i * 0.0025;
		for (int s_i = -40; s_i <= 40; s_i++)
		{
			double cs = (double)s_i * 0.0002;
			double score = 0.0;
			for (int64_t i = 0; i < M; i++)
			{
				double target = st[i] - (ca + cs * sq[i]);
				int64_t b = (int64_t)(target * bin_scale);
				if (b < 0 || b >= n_bins)
					continue;
				int64_t lo = (b > 1) ? bin_idx[b - 2] : 0;
				int64_t hi = (b + 3 < n_bins) ? bin_idx[b + 3] : in.onset_count;

				double best_d = 0.025;
				for (int64_t k = lo; k < hi; k++)
				{
					double d = fabs(os[k] - target);
					if (d < best_d)
						best_d = d;
				}
				if (best_d < 0.025)
					score += 1.0 - best_d / 0.025;
			}
			score *= (1.0 - 0.04 * (fabs(ca) / 0.10) - 0.04 * (fabs(cs) / 0.008));
			if (score > best_score)
			{
				best_score = score;
				best_a = ca;
				best_slope = cs;
			}
		}
	}

	/* Refine using least squares on all points */
	double a = best_a;
	double slope = best_slope;
	double win = 0.030;
	for (int pass_i = 0; pass_i < 3; pass_i++)
	{
		int64_t n = 0;
		double sq_sum = 0.0;
		double sr_sum = 0.0;
		double sqq_sum = 0.0;
		double sqr_sum = 0.0;
		for (int64_t i = 0; i < in.pts_count; i++)
		{
			double target = in.pts_t[i] - (a + slope * in.pts_q[i]);
			int64_t b = (int64_t)(target * bin_scale);
			if (b < 0 || b >= n_bins)
				continue;
			int64_t lo = (b > 2) ? bin_idx[b - 3] : 0;
			int64_t hi = (b + 4 < n_bins) ? bin_idx[b + 4] : in.onset_count;

			double best_d = win;
			double hit = -1.0;
			for (int64_t k = lo; k < hi; k++)
			{
				double d = fabs(os[k] - target);
				if (d < best_d)
				{
					best_d = d;
					hit = os[k];
				}
			}
			if (hit < 0.0)
				continue;
			double q_val = in.pts_q[i];
			double r_val = (in.pts_t[i] - hit) * 1000.0;
			n++;
			sq_sum += q_val;
			sr_sum += r_val;
			sqq_sum += q_val * q_val;
			sqr_sum += q_val * r_val;
		}
		if (n < 6)
			break;
		double den = (double)n * sqq_sum - sq_sum * sq_sum;
		if (fabs(den) < 1e-9)
		{
			a = (sr_sum / (double)n) / 1000.0;
			slope = 0.0;
		}
		else
		{
			double fit_slope = ((double)n * sqr_sum - sq_sum * sr_sum) / den;
			double fit_a = (sr_sum - fit_slope * sq_sum) / (double)n;
			a = fit_a / 1000.0;
			slope = fit_slope / 1000.0;
		}
		win = 0.020;
	}

	::free(os);
	::free(bin_idx);
	::free(sq);
	::free(st);

	out["a"] = a;
	out["slope"] = slope;
	return (out);
}

Dictionary TaikoAudio::drift_fit(const PackedFloat64Array &pts_t,
	const PackedFloat64Array &pts_q) const
{
	s_drift_input in;

	in.pts_t = pts_t.ptr();
	in.pts_q = pts_q.ptr();
	in.pts_count = pts_t.size();
	if (pts_q.size() < in.pts_count)
		in.pts_count = pts_q.size();
	in.onset_list = onset_list;
	in.onset_count = onset_count;
	in.rate = (double)sample_rate;
	return (run_drift_trend(in));
}

Dictionary TaikoAudio::drift_trend(const PackedFloat64Array &pts_t,
	const PackedFloat64Array &pts_q, const PackedInt64Array &onsets,
	double rate)
{
	s_drift_input in;

	in.pts_t = pts_t.ptr();
	in.pts_q = pts_q.ptr();
	in.pts_count = pts_t.size();
	if (pts_q.size() < in.pts_count)
		in.pts_count = pts_q.size();
	in.onset_list = onsets.ptr();
	in.onset_count = onsets.size();
	in.rate = rate;
	return (run_drift_trend(in));
}

/* ---- time stretch (WSOLA) -------------------------------------------- */

/* The song at another tempo, its pitch kept: waveform-similarity overlap-add.
   Windows of WIN_S seconds are laid every half window on the output, each
   taken from around where the tempo puts it in the input (input hop = output
   hop * rate), moved within +-SEEK_S to the spot that best continues the
   window laid before it (the most cross-correlation, searched on a 4x
   decimated mono mix, then refined to the sample), and added under a Hann
   window (two halves overlap to 1). Stereo in, 16-bit stereo out. */
# define WIN_S 0.046
# define SEEK_S 0.012
# define DECIM 4

static double corr(const float *a, const float *b, int n)
{
	double s = 0.0, ea = 0.0, eb = 0.0;

	for (int i = 0; i < n; i++)
	{
		s += (double)a[i] * b[i];
		ea += (double)a[i] * a[i];
		eb += (double)b[i] * b[i];
	}
	return (s / sqrt(ea * eb + 1e-12));
}

static float *wsola(const float *in, size_t frames, int srate, double rate,
		size_t *out_frames)
{
	int win = (int)(WIN_S * srate) & ~1;
	int hs = win / 2;
	int seek = (int)(SEEK_S * srate);
	double ha = hs * rate;
	size_t n_out = (size_t)((double)frames / rate) + (size_t)win;
	float *out = (float *)calloc(n_out * 2, sizeof(float));
	size_t dn = frames / DECIM + 1;
	float *mono = (float *)malloc(dn * sizeof(float));
	float *hann = (float *)malloc((size_t)win * sizeof(float));
	int dwin = win / DECIM;
	int dseek = seek / DECIM;
	size_t written = 0;
	long prev = 0;

	if (out == NULL || mono == NULL || hann == NULL)
	{
		free(out);
		free(mono);
		free(hann);
		return (NULL);
	}
	for (size_t i = 0; i < dn; i++)  /* the search's signal: mono, 4x decimated */
	{
		double acc = 0.0;
		int c = 0;

		for (int k = 0; k < DECIM && i * DECIM + k < frames; k++, c++)
			acc += in[2 * (i * DECIM + k)] + in[2 * (i * DECIM + k) + 1];
		mono[i] = c ? (float)(acc / (2.0 * c)) : 0.0f;
	}
	for (int i = 0; i < win; i++)
		hann[i] = 0.5f - 0.5f * (float)cos(2.0 * M_PI * i / win);
	for (size_t k = 0;; k++)
	{
		long target = (long)llround((double)k * ha);
		long pos = target;
		size_t o = k * (size_t)hs;

		if ((size_t)target + (size_t)win + (size_t)seek + (size_t)hs >= frames || o + (size_t)win > n_out)
			break;
		if (k > 0)
		{
			/* the best match for the natural continuation of the last window */
			long nat = prev + hs;
			long dnat = nat / DECIM;
			double best = -2.0;
			long bd = 0;

			for (long d = -dseek; d <= dseek; d++)
			{
				long c0 = target / DECIM + d;

				if (c0 < 0 || (size_t)(c0 + dwin) >= dn || (size_t)(dnat + dwin) >= dn)
					continue;
				double v = corr(mono + dnat, mono + c0, dwin);
				if (v > best)
				{
					best = v;
					bd = d;
				}
			}
			pos = target + bd * DECIM;
			/* refine to the sample, +-DECIM, on the full-rate mix */
			{
				double b2 = -2.0;
				long p2 = pos;

				for (long d = -DECIM; d <= DECIM; d++)
				{
					long c0 = pos + d;
					double s2 = 0.0, e1 = 0.0, e2 = 0.0;

					if (c0 < 0 || (size_t)(c0 + hs) >= frames || (size_t)(nat + hs) >= frames)
						continue;
					for (int i = 0; i < hs; i += 2)
					{
						double a = in[2 * (nat + i)] + in[2 * (nat + i) + 1];
						double b = in[2 * (c0 + i)] + in[2 * (c0 + i) + 1];
						s2 += a * b;
						e1 += a * a;
						e2 += b * b;
					}
					double v = s2 / sqrt(e1 * e2 + 1e-12);
					if (v > b2)
					{
						b2 = v;
						p2 = c0;
					}
				}
				pos = p2;
			}
			if (pos < 0)
				pos = 0;
		}
		for (int i = 0; i < win; i++)
		{
			out[2 * (o + i)] += in[2 * (pos + i)] * hann[i];
			out[2 * (o + i) + 1] += in[2 * (pos + i) + 1] * hann[i];
		}
		prev = pos;
		written = o + (size_t)win;
	}
	free(mono);
	free(hann);
	*out_frames = written;
	return (out);
}

/* The song at `rate` x its tempo, pitch kept, as a stream to play at 1x
   (null on failure). Plain C until the stream is made: can run on a worker. */
Ref<AudioStreamWAV> TaikoAudio::stretch(const String &path, double rate)
{
	const CharString path_text = path.utf8();
	size_t len = 0;
	unsigned char *bytes = read_whole_file(path_text.get_data(), &len);
	float *pcm = NULL;
	size_t frames = 0;
	int srate = 0;
	char err[256];
	int fmt;
	Ref<AudioStreamWAV> out;

	if (bytes == NULL || rate <= 0.0)
	{
		::free(bytes);
		return (out);
	}
	fmt = tp_sniff(bytes, len);
	if (fmt < 0 || tp_decode_stereo(bytes, len, (e_tp_format)fmt, &pcm,
			&frames, &srate, err, sizeof(err)) != 0)
	{
		::free(bytes);
		return (out);
	}
	::free(bytes);
	size_t n = frames;
	float *st = pcm;
	if (fabs(rate - 1.0) > 1e-6)
	{
		st = wsola(pcm, frames, srate, rate, &n);
		::free(pcm);
		if (st == NULL)
			return (out);
	}
	PackedByteArray data;
	data.resize((int64_t)(n * 4));
	uint8_t *w = data.ptrw();
	for (size_t i = 0; i < n * 2; i++)
	{
		float v = st[i];
		v = v > 1.0f ? 1.0f : (v < -1.0f ? -1.0f : v);
		int16_t q = (int16_t)lrintf(v * 32767.0f);
		w[2 * i] = (uint8_t)(q & 0xff);
		w[2 * i + 1] = (uint8_t)((q >> 8) & 0xff);
	}
	::free(st);
	out.instantiate();
	out->set_format(AudioStreamWAV::FORMAT_16_BITS);
	out->set_stereo(true);
	out->set_mix_rate((int32_t)srate);
	out->set_data(data);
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
	ClassDB::bind_method(D_METHOD("drift_fit", "points_t", "points_q"),
		&TaikoAudio::drift_fit);
	ClassDB::bind_static_method("TaikoAudio",
		D_METHOD("drift_trend", "points_t", "points_q", "onsets", "rate"),
		&TaikoAudio::drift_trend);
	ClassDB::bind_static_method("TaikoAudio",
		D_METHOD("stretch", "path", "rate"), &TaikoAudio::stretch);
}
