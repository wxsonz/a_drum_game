/* engine/godot/bridge/drum_out.c: see drum_out.h */
#include <pthread.h>
#include <stdlib.h>
#include <string.h>
#include <pipewire/pipewire.h>
#include <spa/param/audio/format-utils.h>
#include "drum_out.h"

typedef struct s_drum_sample
{
	float	*data;
	int		frames;
}	t_drum_sample;

typedef struct s_drum_voice
{
	int		slot;
	int		at;		/* next frame */
	int		live;
}	t_drum_voice;

typedef struct s_drum_out
{
	struct pw_thread_loop	*loop;
	struct pw_stream		*stream;
	pthread_mutex_t	lock;	/* guards what is below; held only briefly */
	t_drum_sample	samples[DRUM_SLOTS];
	t_drum_voice	voices[DRUM_VOICES];	/* a ring: next is the oldest */
	int				next;
	float			gain;
}	t_drum_out;

static t_drum_out	g_out = {.lock = PTHREAD_MUTEX_INITIALIZER, .gain = 1.0f};

/* frames of silence, then every live voice added */
static void	drum_mix(float *out, int frames)
{
	const t_drum_sample	*s;
	t_drum_voice		*v;
	int					n;
	int					i;
	int					k;

	for (i = 0; i < DRUM_VOICES; i += 1)
	{
		v = &g_out.voices[i];
		if (!v->live)
			continue ;
		s = &g_out.samples[v->slot];
		n = s->frames - v->at;
		if (n > frames)
			n = frames;
		for (k = 0; k < n * 2; k += 1)
			out[k] += s->data[v->at * 2 + k] * g_out.gain;
		v->at += n;
		v->live = v->at < s->frames;
	}
	for (k = 0; k < frames * 2; k += 1)
		out[k] = out[k] > 1.0f ? 1.0f : out[k] < -1.0f ? -1.0f : out[k];
}

/* the sound server's thread. A lock held elsewhere is a moment from free */
static void	drum_process(void *data)
{
	struct pw_buffer	*b;
	struct spa_data		*d;
	int					frames;

	(void)data;
	b = pw_stream_dequeue_buffer(g_out.stream);
	if (b == NULL)
		return ;
	d = &b->buffer->datas[0];
	frames = (int)(d->maxsize / (2 * sizeof(float)));
	if (b->requested > 0 && (int)b->requested < frames)
		frames = (int)b->requested;
	memset(d->data, 0, frames * 2 * sizeof(float));
	pthread_mutex_lock(&g_out.lock);
	drum_mix(d->data, frames);
	pthread_mutex_unlock(&g_out.lock);
	d->chunk->offset = 0;
	d->chunk->stride = 2 * sizeof(float);
	d->chunk->size = frames * 2 * sizeof(float);
	pw_stream_queue_buffer(g_out.stream, b);
}

static const struct pw_stream_events	g_events = {
	.version = PW_VERSION_STREAM_EVENTS,
	.process = drum_process,
};

static int	drum_connect(int frames)
{
	uint8_t						buf[1024];
	struct spa_pod_builder		builder = SPA_POD_BUILDER_INIT(buf, sizeof(buf));
	struct spa_audio_info_raw	info = {.format = SPA_AUDIO_FORMAT_F32,
		.rate = DRUM_RATE, .channels = 2,
		.position = {SPA_AUDIO_CHANNEL_FL, SPA_AUDIO_CHANNEL_FR}};
	const struct spa_pod		*params[1];
	struct pw_properties		*props;

	props = pw_properties_new(PW_KEY_MEDIA_TYPE, "Audio",
			PW_KEY_MEDIA_CATEGORY, "Playback", PW_KEY_MEDIA_ROLE, "Game",
			PW_KEY_NODE_NAME, "taiko-drum", NULL);
	pw_properties_setf(props, PW_KEY_NODE_LATENCY, "%d/%d", frames, DRUM_RATE);
	g_out.stream = pw_stream_new_simple(pw_thread_loop_get_loop(g_out.loop),
			"Taiko drum", props, &g_events, NULL);
	if (g_out.stream == NULL)
		return (-1);
	params[0] = spa_format_audio_raw_build(&builder, SPA_PARAM_EnumFormat,
			&info);
	return (pw_stream_connect(g_out.stream, PW_DIRECTION_OUTPUT, PW_ID_ANY,
			PW_STREAM_FLAG_AUTOCONNECT | PW_STREAM_FLAG_MAP_BUFFERS
			| PW_STREAM_FLAG_RT_PROCESS, params, 1));
}

int	drum_out_open(int frames)
{
	if (g_out.loop != NULL)
		return (0);
	pw_init(NULL, NULL);
	g_out.loop = pw_thread_loop_new("taiko-drum", NULL);
	if (g_out.loop == NULL)
		return (-1);
	if (drum_connect(frames) < 0 || pw_thread_loop_start(g_out.loop) < 0)
	{
		drum_out_close();
		return (-1);
	}
	return (0);
}

void	drum_out_close(void)
{
	int	i;

	if (g_out.loop != NULL)
		pw_thread_loop_stop(g_out.loop);
	if (g_out.stream != NULL)
		pw_stream_destroy(g_out.stream);
	if (g_out.loop != NULL)
	{
		pw_thread_loop_destroy(g_out.loop);
		pw_deinit();
	}
	g_out.stream = NULL;
	g_out.loop = NULL;
	memset(g_out.voices, 0, sizeof(g_out.voices));
	for (i = 0; i < DRUM_SLOTS; i += 1)
	{
		free(g_out.samples[i].data);
		g_out.samples[i] = (t_drum_sample){NULL, 0};
	}
}

void	drum_out_sample(int slot, const float *stereo, int frames)
{
	float	*copy;
	float	*old;
	int		i;

	if (slot < 0 || slot >= DRUM_SLOTS || frames < 0)
		return ;
	copy = NULL;
	if (frames > 0)
		copy = malloc(frames * 2 * sizeof(float));
	if (copy != NULL)
		memcpy(copy, stereo, frames * 2 * sizeof(float));
	pthread_mutex_lock(&g_out.lock);
	for (i = 0; i < DRUM_VOICES; i += 1)
		if (g_out.voices[i].slot == slot)
			g_out.voices[i].live = 0;
	old = g_out.samples[slot].data;
	g_out.samples[slot] = (t_drum_sample){copy, copy != NULL ? frames : 0};
	pthread_mutex_unlock(&g_out.lock);
	free(old);
}

void	drum_out_gain(float gain)
{
	pthread_mutex_lock(&g_out.lock);
	g_out.gain = gain;
	pthread_mutex_unlock(&g_out.lock);
}

void	drum_out_play(int slot)
{
	if (slot < 0 || slot >= DRUM_SLOTS)
		return ;
	pthread_mutex_lock(&g_out.lock);
	if (g_out.samples[slot].frames > 0)
	{
		g_out.voices[g_out.next] = (t_drum_voice){slot, 0, 1};
		g_out.next = (g_out.next + 1) % DRUM_VOICES;
	}
	pthread_mutex_unlock(&g_out.lock);
}
