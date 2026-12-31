#include "whisper_shim.h"

#include <stdlib.h>
#include <string.h>
#include <whisper.h>

struct shim_model {
    struct whisper_context * context;
};

// whisper.cpp logs to stderr by default. Dictation should leave no trace in system logs.
static void ignore_log(enum ggml_log_level level, const char * text, void * data) {
    (void) level;
    (void) text;
    (void) data;
}

shim_model * shim_open(const char * path) {
    whisper_log_set(ignore_log, NULL);
    struct whisper_context_params params = whisper_context_default_params();
    struct whisper_context * context = whisper_init_from_file_with_params(path, params);
    if (context == NULL) return NULL;
    shim_model * model = malloc(sizeof(shim_model));
    if (model == NULL) {
        whisper_free(context);
        return NULL;
    }
    model->context = context;
    return model;
}

void shim_close(shim_model * model) {
    if (model == NULL) return;
    whisper_free(model->context);
    free(model);
}

char * shim_transcribe(shim_model * model, const float * samples, int32_t count,
                       const char * prompt, int32_t beam_size, int32_t threads) {
    struct whisper_full_params params = whisper_full_default_params(
        beam_size > 1 ? WHISPER_SAMPLING_BEAM_SEARCH : WHISPER_SAMPLING_GREEDY);
    if (beam_size > 1) params.beam_search.beam_size = beam_size;
    params.n_threads = threads;
    params.language = "de"; // the model writes Standard German
    params.translate = false;
    params.no_context = true;
    params.initial_prompt = prompt;
    params.suppress_nst = true;
    params.print_progress = false;
    params.print_realtime = false;
    params.print_timestamps = false;
    // Whisper works in 30 second windows and needs timestamps to continue cleanly in the next one.
    params.no_timestamps = count < 29 * WHISPER_SAMPLE_RATE;

    if (whisper_full(model->context, params, samples, count) != 0) return NULL;

    const int segments = whisper_full_n_segments(model->context);
    size_t length = 1;
    for (int i = 0; i < segments; i++) length += strlen(whisper_full_get_segment_text(model->context, i));
    char * text = malloc(length);
    if (text == NULL) return NULL;
    text[0] = '\0';
    for (int i = 0; i < segments; i++) strcat(text, whisper_full_get_segment_text(model->context, i));
    return text;
}
