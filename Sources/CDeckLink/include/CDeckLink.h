#ifndef KOSA_CDECKLINK_H
#define KOSA_CDECKLINK_H
#include <stdint.h>
#ifdef __cplusplus
extern "C" {
#endif
typedef struct CDeckLinkSession CDeckLinkSession;
// BGRA bytes are valid only inside this callback. Copy before returning.
typedef void (*CDeckLinkFrameCallback)(void *context, const uint8_t *bgra, int32_t width, int32_t height, int32_t rowBytes, int64_t timestampNanoseconds, int64_t durationNanoseconds);
typedef void (*CDeckLinkAudioCallback)(void *context, const uint8_t *pcm, int32_t sampleFrames, int64_t timestampNanoseconds);
typedef void (*CDeckLinkErrorCallback)(void *context, const char *message);
char *CDeckLinkCopyDevicesJSON(char **error);
CDeckLinkSession *CDeckLinkCreate(void);
void CDeckLinkDestroy(CDeckLinkSession *session);
int32_t CDeckLinkStart(CDeckLinkSession *session, uint32_t deviceIndex,
                     uint32_t connection, uint32_t initialMode,
                     CDeckLinkFrameCallback onFrame, CDeckLinkAudioCallback onAudio, CDeckLinkErrorCallback onError,
                     void *context, char **error);
void CDeckLinkStop(CDeckLinkSession *session);
int32_t CDeckLinkIsRunning(CDeckLinkSession *session);
void CDeckLinkFreeString(char *value);
#ifdef __cplusplus
}
#endif
#endif
