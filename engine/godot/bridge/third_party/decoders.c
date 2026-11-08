/* third_party/decoders.c: stb_vorbis, dr_mp3 and dr_wav compiled behind
   one call. The libraries are vendored code compiled with warnings off
   (the Makefile rule); only the glue below is ours. */
# include "decoders.h"

# include <stdarg.h>
# include <stdio.h>
# include <stdlib.h>
# include <string.h>

# define STB_VORBIS_NO_STDIO 1
# define STB_VORBIS_NO_PUSHDATA_API 1
# include "stb_vorbis.c"

# define DR_MP3_IMPLEMENTATION
# include "dr_mp3.h"

# define DR_WAV_IMPLEMENTATION
# include "dr_wav.h"

/* ---- a growable float buffer ------------------------------------- */

typedef struct s_tp_buf {
	float	*data;
	size_t	count;
	size_t	cap;
} s_tp_buf;

static int buf_reserve(s_tp_buf *b, size_t extra)
{
	size_t want = b->count + extra;
	size_t cap = b->cap;
	float *grown;

	if (want <= cap)
		return (0);
	if (cap == 0)
		cap = 4096;
	while (cap < want)
		cap *= 2;
	grown = (float *)realloc(b->data, cap * sizeof(*grown));
	if (grown == NULL)
		return (-1);
	b->data = grown;
	b->cap = cap;
	return (0);
}

/* one interleaved frame block: the mean of the channels (mono), or with
   stereo two floats a frame, left and right (a mono file twice, the first
   two channels of a wider one) */
static void buf_add_interleaved(s_tp_buf *b, const float *frames,
		size_t frame_count, int channels, int stereo)
{
	const float inv = 1.0f / (float)channels;
	size_t i;
	int ch;

	for (i = 0; i < frame_count; i++)
	{
		const float *f = frames + i * (size_t)channels;

		if (stereo)
		{
			b->data[b->count + 2 * i] = f[0];
			b->data[b->count + 2 * i + 1] = channels > 1 ? f[1] : f[0];
			continue;
		}
		{
			float sum = 0.0f;

			for (ch = 0; ch < channels; ch++)
				sum += f[ch];
			b->data[b->count + i] = sum * inv;
		}
	}
	b->count += frame_count * (stereo ? 2 : 1);
}

static void set_err(char *err, size_t err_cap, const char *format, ...)
{
	va_list args;

	if (err == NULL || err_cap == 0)
		return;
	va_start(args, format);
	vsnprintf(err, err_cap, format, args);
	va_end(args);
}

/* ---- Ogg Vorbis (stb_vorbis) -------------------------------------- */

static int decode_ogg(const void *buf, size_t len, s_tp_buf *out,
		int *rate, char *err, size_t err_cap, int stereo)
{
	int stb_err = 0;
	stb_vorbis *v = stb_vorbis_open_memory((const unsigned char *)buf,
		(int)len, &stb_err, NULL);
	stb_vorbis_info info;
	float **frame_data;
	int channels;
	int n;

	if (v == NULL)
	{
		set_err(err, err_cap, "ogg: stb_vorbis error %d", stb_err);
		return (-1);
	}
	info = stb_vorbis_get_info(v);
	*rate = (int)info.sample_rate;
	frame_data = NULL;
	for (;;)
	{
		n = stb_vorbis_get_frame_float(v, &channels, &frame_data);
		if (n <= 0)
			break;
		if (buf_reserve(out, (size_t)n * (stereo ? 2 : 1)) != 0)
		{
			stb_vorbis_close(v);
			set_err(err, err_cap, "ogg: out of memory");
			return (-1);
		}
		/* stb_vorbis hands the frame out as one pointer per channel */
		{
			const float inv = 1.0f / (float)channels;
			size_t i;
			int ch;

			for (i = 0; i < (size_t)n; i++)
			{
				float sum = 0.0f;

				if (stereo)
				{
					out->data[out->count + 2 * i] = frame_data[0][i];
					out->data[out->count + 2 * i + 1] = frame_data[channels > 1 ? 1 : 0][i];
					continue;
				}
				for (ch = 0; ch < channels; ch++)
					sum += frame_data[ch][i];
				out->data[out->count + i] = sum * inv;
			}
			out->count += (size_t)n * (stereo ? 2 : 1);
		}
	}
	stb_vorbis_close(v);
	if (out->count == 0)
	{
		set_err(err, err_cap, "ogg: no audio decoded");
		return (-1);
	}
	return (0);
}

/* ---- MP3 (dr_mp3) -------------------------------------------------- */

static int decode_mp3(const void *buf, size_t len, s_tp_buf *out,
		int *rate, char *err, size_t err_cap, int stereo)
{
	drmp3 mp3;
	drmp3_uint64 total;
	float *chunk;
	drmp3_uint64 left;

	if (!drmp3_init_memory(&mp3, buf, len, NULL))
	{
		set_err(err, err_cap, "mp3: not a valid MP3 stream");
		return (-1);
	}
	*rate = (int)mp3.sampleRate;
	total = drmp3_get_pcm_frame_count(&mp3);
	chunk = (float *)malloc((size_t)mp3.channels * 8192
		* sizeof(*chunk));
	if (chunk == NULL)
	{
		drmp3_uninit(&mp3);
		set_err(err, err_cap, "mp3: out of memory");
		return (-1);
	}
	left = total;
	while (left > 0)
	{
		drmp3_uint64 want = left < 8192 ? left : 8192;
		drmp3_uint64 got = drmp3_read_pcm_frames_f32(&mp3, want, chunk);

		if (got == 0)
			break;
		if (buf_reserve(out, (size_t)got * (stereo ? 2 : 1)) != 0)
		{
			free(chunk);
			drmp3_uninit(&mp3);
			set_err(err, err_cap, "mp3: out of memory");
			return (-1);
		}
		buf_add_interleaved(out, chunk, (size_t)got,
			(int)mp3.channels, stereo);
		left -= got;
	}
	free(chunk);
	drmp3_uninit(&mp3);
	if (out->count == 0)
	{
		set_err(err, err_cap, "mp3: no audio decoded");
		return (-1);
	}
	return (0);
}

/* ---- WAV (dr_wav) --------------------------------------------------- */

static int decode_wav(const void *buf, size_t len, s_tp_buf *out,
		int *rate, char *err, size_t err_cap, int stereo)
{
	drwav wav;
	drwav_uint64 total;
	float *chunk;
	drwav_uint64 left;

	if (!drwav_init_memory(&wav, buf, len, NULL))
	{
		set_err(err, err_cap, "wav: not a valid WAV file");
		return (-1);
	}
	*rate = (int)wav.sampleRate;
	total = wav.totalPCMFrameCount;
	chunk = (float *)malloc((size_t)wav.channels * 8192 * sizeof(*chunk));
	if (chunk == NULL)
	{
		drwav_uninit(&wav);
		set_err(err, err_cap, "wav: out of memory");
		return (-1);
	}
	left = total;
	while (left > 0)
	{
		drwav_uint64 want = left < 8192 ? left : 8192;
		drwav_uint64 got = drwav_read_pcm_frames_f32(&wav, want, chunk);

		if (got == 0)
			break;
		if (buf_reserve(out, (size_t)got * (stereo ? 2 : 1)) != 0)
		{
			free(chunk);
			drwav_uninit(&wav);
			set_err(err, err_cap, "wav: out of memory");
			return (-1);
		}
		buf_add_interleaved(out, chunk, (size_t)got, (int)wav.channels, stereo);
		left -= got;
	}
	free(chunk);
	drwav_uninit(&wav);
	if (out->count == 0)
	{
		set_err(err, err_cap, "wav: no audio decoded");
		return (-1);
	}
	return (0);
}

/* ---- the one call ---------------------------------------------------- */

int tp_sniff(const unsigned char *buf, size_t len)
{
	if (len >= 12 && memcmp(buf, "RIFF", 4) == 0
			&& memcmp(buf + 8, "WAVE", 4) == 0)
		return (TP_WAV);
	if (len >= 4 && memcmp(buf, "OggS", 4) == 0)
		return (TP_OGG);
	if (len >= 3 && memcmp(buf, "ID3", 3) == 0)
		return (TP_MP3);
	if (len >= 2 && buf[0] == 0xff && (buf[1] & 0xe0) == 0xe0)
		return (TP_MP3);
	return (-1);
}

static int decode_any(const void *buf, size_t len, e_tp_format fmt,
		float **out, size_t *out_count, int *out_rate,
		char *err, size_t err_cap, int stereo)
{
	s_tp_buf b;
	int rate = 0;
	int failed;

	if (err != NULL && err_cap > 0)
		err[0] = '\0';
	b.data = NULL;
	b.count = 0;
	b.cap = 0;
	switch (fmt)
	{
	case TP_OGG:
		failed = decode_ogg(buf, len, &b, &rate, err, err_cap, stereo);
		break;
	case TP_MP3:
		failed = decode_mp3(buf, len, &b, &rate, err, err_cap, stereo);
		break;
	case TP_WAV:
		failed = decode_wav(buf, len, &b, &rate, err, err_cap, stereo);
		break;
	default:
		set_err(err, err_cap, "unknown format");
		failed = -1;
		break;
	}
	if (failed != 0)
	{
		free(b.data);
		return (-1);
	}
	*out = b.data;
	*out_count = b.count;
	*out_rate = rate;
	return (0);
}

int tp_decode(const void *buf, size_t len, e_tp_format fmt,
		float **out, size_t *out_count, int *out_rate,
		char *err, size_t err_cap)
{
	return (decode_any(buf, len, fmt, out, out_count, out_rate, err, err_cap, 0));
}

int tp_decode_stereo(const void *buf, size_t len, e_tp_format fmt,
		float **out, size_t *out_frames, int *out_rate,
		char *err, size_t err_cap)
{
	size_t count = 0;
	int r = decode_any(buf, len, fmt, out, &count, out_rate, err, err_cap, 1);

	*out_frames = count / 2;
	return (r);
}
