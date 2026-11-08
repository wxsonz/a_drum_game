/* third_party/decoders.h: the three vendored decoders behind one small
   C API, so the bridge never sees a library type. Everything decodes the
   whole file to mono float32 (the mean of the channels) at the file's
   own rate. */
#ifndef TAIKO_DECODERS_H
# define TAIKO_DECODERS_H

# include <stddef.h>

# ifdef __cplusplus
extern "C" {
# endif

/* e_tp_format: what the bytes are, sniffed from the file's magic */
typedef enum e_tp_format {
	TP_OGG = 0,
	TP_MP3 = 1,
	TP_WAV = 2,
	TP_FORMAT_COUNT = 3
} e_tp_format;

/* 1. what format the bytes look like, or -1 if none of the three */
int tp_sniff(const unsigned char *buf, size_t len);

/* 2. decode the whole file: *out is a malloc'd mono float32 array of
   *out_count samples at *out_rate. Returns 0, or -1 with err set. */
int tp_decode(const void *buf, size_t len, e_tp_format fmt,
		float **out, size_t *out_count, int *out_rate,
		char *err, size_t err_cap);

/* 3. the same, keeping two channels: *out is interleaved stereo float32
   (left, right), *out_frames frames. A mono file comes out twice. */
int tp_decode_stereo(const void *buf, size_t len, e_tp_format fmt,
		float **out, size_t *out_frames, int *out_rate,
		char *err, size_t err_cap);

# ifdef __cplusplus
}
# endif

#endif
