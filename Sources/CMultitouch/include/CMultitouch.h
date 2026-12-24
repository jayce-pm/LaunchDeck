#ifndef CMULTITOUCH_H
#define CMULTITOUCH_H

#include <stdint.h>
#include <stdbool.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef struct {
    int32_t identifier;
    uint32_t state;
    float x;
    float y;
    float vx;
    float vy;
    float size;
} LDTouchPoint;

typedef void (*LDMultitouchCallback)(int32_t count, const LDTouchPoint *points, double timestamp);

/// Starts listening to all connected multitouch trackpad devices.
/// Returns the number of devices started (0 if unavailable).
int32_t ld_multitouch_start(LDMultitouchCallback callback);

/// Stops listening and releases multitouch device references.
void ld_multitouch_stop(void);

/// Returns the number of currently active multitouch devices.
int32_t ld_multitouch_device_count(void);

#ifdef __cplusplus
}
#endif

#endif /* CMULTITOUCH_H */
