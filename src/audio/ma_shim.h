// Thin C surface over miniaudio for S.M.B. — keeps the huge miniaudio
// header out of Zig's @cImport (translate-c only sees these few funcs).
#ifndef SMB_MA_SHIM_H
#define SMB_MA_SHIM_H

// Returns 0 on success.
int smb_audio_init(void);
void smb_audio_uninit(void);

// Fire-and-forget sound effect from a file (decoded once, cached by path
// in miniaudio's resource manager). volume 0..1, pitch 1.0 = normal.
void smb_audio_play(const char *path, float volume, float pitch);

// Streaming, looping background music. Returns 0 on success.
int smb_audio_music_play(const char *path, float volume);
// Crossfade to another track over `ms`. The old one remembers where it was: fade
// back to it later and it goes on from there (until smb_audio_music_play, which
// starts fresh and forgets). No-op if `path` is already playing.
int smb_audio_music_fade(const char *path, float volume, int ms);
void smb_audio_music_stop(void);
void smb_audio_music_set_volume(float v);

// Master volume (0..1) for everything.
void smb_audio_set_master_volume(float v);

#endif
