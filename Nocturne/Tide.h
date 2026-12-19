#pragma once
#include <stdint.h>
typedef struct Tide Tide;
Tide *tideCreate(void);
void tideDestroy(Tide *d);
void tideSet(Tide *d, float sea, float rain, float wind, float pad, float night, float morning);
void tideWake(Tide *d, float fraction);
void tideRender(Tide *d, float *left, float *right, uint32_t frames);
// Depth and pace are normalized targets. Render-thread smoothing preserves phase.
void tideGuide(Tide *d, float depth, float pace);
// Audio render phase in half cycles. [0,1) is expansion and [1,2) release.
float tideBreath(Tide *d);
// Smoothed stereo power at the output of the synthesizer, before device volume.
float tidePower(Tide *d);
