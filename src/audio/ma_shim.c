// miniaudio backend for S.M.B.
//
// One ma_engine (owns the device + its own audio thread + the mixer).
// SFX play through a small pool of managed voices so each shot can carry
// its own volume and pitch; finished voices are recycled. Music is one
// streaming, looping sound. No SDL, no FFmpeg — on macOS this is pure
// CoreAudio (a system framework, nothing to install).

#ifdef __APPLE__
#define MA_NO_RUNTIME_LINKING // link the Apple frameworks directly
#endif
#define MA_NO_ENCODING // playback only
#define MA_IMPLEMENTATION
#include "miniaudio.h"

#include "ma_shim.h"

#include <stdio.h>
#include <string.h>

#define SMB_VOICES 24

static ma_engine g_engine;
static int g_inited = 0;

static ma_sound g_voices[SMB_VOICES];
static int g_voice_init[SMB_VOICES];

// Two decks: one plays, the other fades out after a crossfade (or is free).
static ma_sound g_music[2];
static int g_deck_active[2];
static char g_deck_path[2][256];
static int g_cur = 0;

// Where a track was when it was faded out.
#define SMB_RESUMES 32
static struct {
    char path[256];
    ma_uint64 frame;
} g_resume[SMB_RESUMES];
static int g_resume_n = 0;

static void deck_free(int d) {
    if (g_deck_active[d]) {
        ma_sound_uninit(&g_music[d]);
        g_deck_active[d] = 0;
    }
}

static int deck_load(int d, const char *path) {
    deck_free(d);
    ma_uint32 flags = MA_SOUND_FLAG_STREAM | MA_SOUND_FLAG_NO_SPATIALIZATION;
    if (ma_sound_init_from_file(&g_engine, path, flags, NULL, NULL,
                                &g_music[d]) != MA_SUCCESS)
        return -1;
    g_deck_active[d] = 1;
    snprintf(g_deck_path[d], sizeof g_deck_path[d], "%s", path);
    ma_sound_set_looping(&g_music[d], MA_TRUE);
    return 0;
}

static void remember(int d) {
    ma_uint64 at = 0;
    if (ma_sound_get_cursor_in_pcm_frames(&g_music[d], &at) != MA_SUCCESS)
        return;
    int i = 0;
    while (i < g_resume_n && strcmp(g_resume[i].path, g_deck_path[d]) != 0)
        i++;
    if (i == SMB_RESUMES)
        return;
    if (i == g_resume_n)
        g_resume_n++;
    snprintf(g_resume[i].path, sizeof g_resume[i].path, "%s", g_deck_path[d]);
    g_resume[i].frame = at;
}

int smb_audio_init(void) {
    if (g_inited)
        return 0;
    ma_engine_config cfg = ma_engine_config_init();
    if (ma_engine_init(&cfg, &g_engine) != MA_SUCCESS)
        return -1;
    for (int i = 0; i < SMB_VOICES; i++)
        g_voice_init[i] = 0;
    g_inited = 1;
    return 0;
}

void smb_audio_uninit(void) {
    if (!g_inited)
        return;
    deck_free(0);
    deck_free(1);
    for (int i = 0; i < SMB_VOICES; i++) {
        if (g_voice_init[i]) {
            ma_sound_uninit(&g_voices[i]);
            g_voice_init[i] = 0;
        }
    }
    ma_engine_uninit(&g_engine);
    g_inited = 0;
}

void smb_audio_play(const char *path, float volume, float pitch) {
    if (!g_inited)
        return;

    int slot = -1;
    for (int i = 0; i < SMB_VOICES; i++) {
        if (!g_voice_init[i]) {
            slot = i;
            break;
        }
        if (ma_sound_at_end(&g_voices[i])) {
            ma_sound_uninit(&g_voices[i]);
            g_voice_init[i] = 0;
            slot = i;
            break;
        }
    }
    if (slot < 0) { // all busy: steal the oldest slot
        slot = 0;
        ma_sound_uninit(&g_voices[slot]);
        g_voice_init[slot] = 0;
    }

    ma_uint32 flags = MA_SOUND_FLAG_DECODE | MA_SOUND_FLAG_NO_SPATIALIZATION;
    if (ma_sound_init_from_file(&g_engine, path, flags, NULL, NULL,
                                &g_voices[slot]) != MA_SUCCESS)
        return;
    g_voice_init[slot] = 1;
    ma_sound_set_volume(&g_voices[slot], volume);
    ma_sound_set_pitch(&g_voices[slot], pitch);
    ma_sound_start(&g_voices[slot]);
}

int smb_audio_music_play(const char *path, float volume) {
    if (!g_inited)
        return -1;
    deck_free(0);
    deck_free(1);
    g_resume_n = 0;
    g_cur = 0;
    if (deck_load(0, path) != 0)
        return -1;
    ma_sound_set_volume(&g_music[0], volume);
    ma_sound_start(&g_music[0]);
    return 0;
}

int smb_audio_music_fade(const char *path, float volume, int ms) {
    if (!g_inited)
        return -1;
    if (g_deck_active[g_cur] && strcmp(g_deck_path[g_cur], path) == 0)
        return 0;
    int next = 1 - g_cur;
    if (deck_load(next, path) != 0) // missing file: the old track plays on
        return -1;
    for (int i = 0; i < g_resume_n; i++)
        if (strcmp(g_resume[i].path, path) == 0)
            ma_sound_seek_to_pcm_frame(&g_music[next], g_resume[i].frame);
    ma_sound_set_volume(&g_music[next], volume);
    ma_sound_set_fade_in_milliseconds(&g_music[next], 0.0f, 1.0f, (ma_uint64)ms);
    ma_sound_start(&g_music[next]);
    if (g_deck_active[g_cur]) {
        remember(g_cur);
        ma_sound_stop_with_fade_in_milliseconds(&g_music[g_cur], (ma_uint64)ms);
    }
    g_cur = next;
    return 0;
}

void smb_audio_music_stop(void) {
    if (!g_inited)
        return;
    deck_free(0);
    deck_free(1);
}

void smb_audio_music_set_volume(float v) {
    if (!g_inited)
        return;
    for (int d = 0; d < 2; d++)
        if (g_deck_active[d])
            ma_sound_set_volume(&g_music[d], v);
}

void smb_audio_set_master_volume(float v) {
    if (g_inited)
        ma_engine_set_volume(&g_engine, v);
}
