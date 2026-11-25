/* engine/godot/bridge/drum_out.h: a PipeWire output for short sounds, with
   nothing between it and the sound server. Plain C: no Godot here.
   Samples are stereo float32 at DRUM_RATE. One output per process. */
#ifndef DRUM_OUT_H
# define DRUM_OUT_H

# include <stdint.h>

# ifdef __cplusplus
extern "C" {
# endif

# define DRUM_RATE 48000
# define DRUM_SLOTS 128		/* samples kept */
# define DRUM_VOICES 32		/* sounds at once; the oldest gives way */

/* 1. open the output and its thread; frames is the block asked for.
   Returns 0, or -1 when there is no PipeWire */
int		drum_out_open(int frames);
void	drum_out_close(void);

/* 2. put a sample in a slot: frames stereo frames, copied. 0 frames clears
   it. A sound of that slot still playing is cut */
void	drum_out_sample(int slot, const float *stereo, int frames);

/* 3. 0..1, applied to everything */
void	drum_out_gain(float gain);

/* 4. start a slot's sample in the next block. Any thread */
void	drum_out_play(int slot);

# ifdef __cplusplus
}
# endif

#endif
