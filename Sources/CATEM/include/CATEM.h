#ifndef KOSA_CATEM_H
#define KOSA_CATEM_H

#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct CATEMSession CATEMSession;

typedef enum CATEMCommandKind {
    CATEMCommandProgram = 0,
    CATEMCommandPreview = 1,
    CATEMCommandAux = 2,
    CATEMCommandMacro = 3,
    CATEMCommandCut = 4,
    CATEMCommandAuto = 5
} CATEMCommandKind;

typedef enum CATEMTransition {
    CATEMTransitionCut = 0,
    CATEMTransitionMix = 1,
    CATEMTransitionDip = 2,
    CATEMTransitionWipe = 3,
    CATEMTransitionDVE = 4,
    CATEMTransitionStinger = 5
} CATEMTransition;

// Calls are serialized inside a session. Connect may block for several seconds;
// use a worker queue. Every returned string must be released with CATEMFreeString.
CATEMSession *CATEMCreate(void);
void CATEMDestroy(CATEMSession *session);
int32_t CATEMConnect(CATEMSession *session, const char *host, char **error);
void CATEMDisconnect(CATEMSession *session);
int32_t CATEMIsConnected(CATEMSession *session);
char *CATEMCopySnapshotJSON(CATEMSession *session, char **error);
// Dynamic routing only; metadataRevision changes on input/macro/video-mode events.
char *CATEMCopyOutputStateJSON(CATEMSession *session, char **error);
// Bounded SDK routing notifications with host uptime reception timestamps.
char *CATEMCopyRoutingEventsJSON(CATEMSession *session, char **error);
int32_t CATEMExecute(CATEMSession *session, CATEMCommandKind kind,
                     uint32_t routeIndex, uint64_t inputID,
                     CATEMTransition transition, uint32_t frames, char **error);
void CATEMFreeString(char *string);

#ifdef __cplusplus
}
#endif
#endif
