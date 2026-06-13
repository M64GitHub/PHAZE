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

#define SMB_VOICES 24

static ma_engine g_engine;
static int g_inited = 0;

static ma_sound g_voices[SMB_VOICES];
static int g_voice_init[SMB_VOICES];

static ma_sound g_music;
static int g_music_active = 0;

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
    if (g_music_active) {
        ma_sound_uninit(&g_music);
        g_music_active = 0;
    }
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
    if (g_music_active) {
        ma_sound_uninit(&g_music);
        g_music_active = 0;
    }
    ma_uint32 flags = MA_SOUND_FLAG_STREAM | MA_SOUND_FLAG_NO_SPATIALIZATION;
    if (ma_sound_init_from_file(&g_engine, path, flags, NULL, NULL,
                                &g_music) != MA_SUCCESS)
        return -1;
    g_music_active = 1;
    ma_sound_set_looping(&g_music, MA_TRUE);
    ma_sound_set_volume(&g_music, volume);
    ma_sound_start(&g_music);
    return 0;
}

void smb_audio_music_stop(void) {
    if (g_inited && g_music_active) {
        ma_sound_uninit(&g_music);
        g_music_active = 0;
    }
}

void smb_audio_music_set_volume(float v) {
    if (g_inited && g_music_active)
        ma_sound_set_volume(&g_music, v);
}

void smb_audio_set_master_volume(float v) {
    if (g_inited)
        ma_engine_set_volume(&g_engine, v);
}
