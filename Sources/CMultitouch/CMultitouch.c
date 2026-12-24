#include "CMultitouch.h"
#include <CoreFoundation/CoreFoundation.h>
#include <dlfcn.h>
#include <pthread.h>
#include <stdlib.h>

typedef struct {
    float x;
    float y;
} MTPoint;

typedef struct {
    MTPoint position;
    MTPoint velocity;
} MTVector;

typedef struct {
    int32_t frame;
    double timestamp;
    int32_t pathIndex;
    uint32_t state;
    int32_t fingerID;
    int32_t handID;
    MTVector normalizedVector;
    float zTotal;
    int32_t field9;
    float angle;
    float majorAxis;
    float minorAxis;
    MTVector absoluteVector;
    int32_t field14;
    int32_t field15;
    float zDensity;
} MTTouch;

typedef void *MTDeviceRef;
typedef int (*MTContactCallbackFunction)(MTDeviceRef device, MTTouch *touches, int numTouches, double timestamp, int frame);

typedef CFArrayRef (*MTDeviceCreateListFn)(void);
typedef void (*MTRegisterContactFrameCallbackFn)(MTDeviceRef, MTContactCallbackFunction);
typedef void (*MTUnregisterContactFrameCallbackFn)(MTDeviceRef, MTContactCallbackFunction);
typedef void (*MTDeviceStartFn)(MTDeviceRef, int);
typedef void (*MTDeviceStopFn)(MTDeviceRef);
typedef void (*MTDeviceReleaseFn)(MTDeviceRef);

static void *gFrameworkHandle = NULL;
static MTDeviceCreateListFn gCreateList = NULL;
static MTRegisterContactFrameCallbackFn gRegisterCallback = NULL;
static MTUnregisterContactFrameCallbackFn gUnregisterCallback = NULL;
static MTDeviceStartFn gDeviceStart = NULL;
static MTDeviceStopFn gDeviceStop = NULL;
static MTDeviceReleaseFn gDeviceRelease = NULL;

static pthread_mutex_t gLock = PTHREAD_MUTEX_INITIALIZER;
static LDMultitouchCallback gSwiftCallback = NULL;
static MTDeviceRef *gDevices = NULL;
static int32_t gDeviceCount = 0;

static bool load_framework(void) {
    if (gFrameworkHandle != NULL) {
        return gCreateList != NULL && gRegisterCallback != NULL && gDeviceStart != NULL && gDeviceStop != NULL;
    }
    gFrameworkHandle = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_LAZY);
    if (!gFrameworkHandle) {
        return false;
    }
    gCreateList = (MTDeviceCreateListFn)dlsym(gFrameworkHandle, "MTDeviceCreateList");
    gRegisterCallback = (MTRegisterContactFrameCallbackFn)dlsym(gFrameworkHandle, "MTRegisterContactFrameCallback");
    gUnregisterCallback = (MTUnregisterContactFrameCallbackFn)dlsym(gFrameworkHandle, "MTUnregisterContactFrameCallback");
    gDeviceStart = (MTDeviceStartFn)dlsym(gFrameworkHandle, "MTDeviceStart");
    gDeviceStop = (MTDeviceStopFn)dlsym(gFrameworkHandle, "MTDeviceStop");
    gDeviceRelease = (MTDeviceReleaseFn)dlsym(gFrameworkHandle, "MTDeviceRelease");

    return gCreateList != NULL && gRegisterCallback != NULL && gDeviceStart != NULL && gDeviceStop != NULL;
}

static int mt_frame_callback(MTDeviceRef device, MTTouch *touches, int numTouches, double timestamp, int frame) {
    (void)device;
    (void)frame;

    LDMultitouchCallback cb = gSwiftCallback;
    if (!cb) {
        return 0;
    }

    int clamped = numTouches;
    if (clamped < 0) clamped = 0;
    if (clamped > 16) clamped = 16;

    LDTouchPoint points[16];
    for (int i = 0; i < clamped; i++) {
        points[i].identifier = touches[i].pathIndex;
        points[i].state = touches[i].state;
        points[i].x = touches[i].normalizedVector.position.x;
        points[i].y = touches[i].normalizedVector.position.y;
        points[i].vx = touches[i].normalizedVector.velocity.x;
        points[i].vy = touches[i].normalizedVector.velocity.y;
        points[i].size = touches[i].zTotal;
    }

    cb((int32_t)clamped, points, timestamp);
    return 0;
}

static void stop_locked(void) {
    gSwiftCallback = NULL;
    if (gDevices != NULL) {
        for (int32_t i = 0; i < gDeviceCount; i++) {
            MTDeviceRef dev = gDevices[i];
            if (!dev) continue;
            if (gUnregisterCallback) {
                gUnregisterCallback(dev, mt_frame_callback);
            }
            if (gDeviceStop) {
                gDeviceStop(dev);
            }
            if (gDeviceRelease) {
                gDeviceRelease(dev);
            } else {
                CFRelease(dev);
            }
        }
        free(gDevices);
        gDevices = NULL;
        gDeviceCount = 0;
    }
}

int32_t ld_multitouch_start(LDMultitouchCallback callback) {
    pthread_mutex_lock(&gLock);
    stop_locked();

    if (!load_framework() || callback == NULL) {
        pthread_mutex_unlock(&gLock);
        return 0;
    }

    CFArrayRef list = gCreateList();
    if (!list) {
        pthread_mutex_unlock(&gLock);
        return 0;
    }

    CFIndex count = CFArrayGetCount(list);
    if (count <= 0) {
        CFRelease(list);
        pthread_mutex_unlock(&gLock);
        return 0;
    }

    gDevices = (MTDeviceRef *)calloc((size_t)count, sizeof(MTDeviceRef));
    if (!gDevices) {
        CFRelease(list);
        pthread_mutex_unlock(&gLock);
        return 0;
    }

    gSwiftCallback = callback;
    int32_t started = 0;
    for (CFIndex i = 0; i < count; i++) {
        MTDeviceRef dev = (MTDeviceRef)CFArrayGetValueAtIndex(list, i);
        if (!dev) continue;
        CFRetain(dev);
        gRegisterCallback(dev, mt_frame_callback);
        gDeviceStart(dev, 0);
        gDevices[started++] = dev;
    }

    gDeviceCount = started;
    CFRelease(list);
    pthread_mutex_unlock(&gLock);
    return started;
}

void ld_multitouch_stop(void) {
    pthread_mutex_lock(&gLock);
    stop_locked();
    pthread_mutex_unlock(&gLock);
}

int32_t ld_multitouch_device_count(void) {
    pthread_mutex_lock(&gLock);
    int32_t count = gDeviceCount;
    pthread_mutex_unlock(&gLock);
    return count;
}
