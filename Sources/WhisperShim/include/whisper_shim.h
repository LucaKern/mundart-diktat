#ifndef WHISPER_SHIM_H
#define WHISPER_SHIM_H

#include <stdint.h>

// The few whisper.cpp calls the app needs, so Swift does not depend on its large parameter struct.

typedef struct shim_model shim_model;

/// Returns NULL if the file cannot be loaded.
shim_model * shim_open(const char * path);
void shim_close(shim_model * model);

/// samples: 16 kHz mono. prompt may be NULL. beam_size 1 is fastest.
/// Returns the text, to be freed with free(), or NULL on failure.
char * shim_transcribe(shim_model * model, const float * samples, int32_t count,
                       const char * prompt, int32_t beam_size, int32_t threads);

#endif
