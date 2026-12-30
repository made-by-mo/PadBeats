#ifndef MULTITOUCH_SUPPORT_BRIDGE_H
#define MULTITOUCH_SUPPORT_BRIDGE_H

#include <CoreFoundation/CoreFoundation.h>
#include <stdbool.h>
#include <stddef.h>
#include <stdint.h>

#ifdef __cplusplus
extern "C" {
#endif

typedef void *MTDeviceRef;
typedef CFTypeRef MTActuatorRef;

typedef enum {
    PBMTStageNotTracking = 0,
    PBMTStageStartInRange = 1,
    PBMTStageHoverInRange = 2,
    PBMTStageMakeTouch = 3,
    PBMTStageTouching = 4,
    PBMTStageBreakTouch = 5,
    PBMTStageLingerInRange = 6,
    PBMTStageOutOfRange = 7
} PBMTPathStage;

// Verified arm64e ABI layout from MultitouchSupport v10410.6 (macOS 27.3).
typedef struct __attribute__((packed)) {
    int64_t  frame;           // 0x00
    double   timestamp;       // 0x08
    int32_t  pathIndex;       // 0x10
    int32_t  stage;           // 0x14 (PBMTPathStage)
    int32_t  fingerID;        // 0x18
    int32_t  handID;          // 0x1C
    float    normalizedX;     // 0x20 (0.0 left .. 1.0 right)
    float    normalizedY;     // 0x24 (0.0 bottom .. 1.0 top)
    float    normalizedVelX;  // 0x28
    float    normalizedVelY;  // 0x2C
    float    zTotal;          // 0x30
    float    zDensity;        // 0x34
    float    angleRad;        // 0x38
    float    majorRadiusMM;   // 0x3C
    float    minorRadiusMM;   // 0x40
    float    posMM_X;         // 0x44 (mm from horizontal center)
    float    posMM_Y;         // 0x48 (mm from bottom edge)
    float    velMM_X;         // 0x4C (mm/s)
    float    velMM_Y;         // 0x50 (mm/s)
    uint16_t flags;           // 0x54
    uint16_t reserved;        // 0x56
    float    tiltAngleRad;    // 0x58
    float    forceGrams;      // 0x5C (calibrated Force Touch downward grams)
} MTContactRaw;

#if defined(__STDC_VERSION__) && __STDC_VERSION__ >= 201112L
_Static_assert(sizeof(MTContactRaw) == 96, "MTContactRaw must be exactly 96 bytes");
_Static_assert(offsetof(MTContactRaw, timestamp) == 0x08, "timestamp offset must be 0x08");
_Static_assert(offsetof(MTContactRaw, stage) == 0x14, "stage offset must be 0x14");
_Static_assert(offsetof(MTContactRaw, normalizedX) == 0x20, "normalizedX offset must be 0x20");
_Static_assert(offsetof(MTContactRaw, normalizedY) == 0x24, "normalizedY offset must be 0x24");
_Static_assert(offsetof(MTContactRaw, zTotal) == 0x30, "zTotal offset must be 0x30");
_Static_assert(offsetof(MTContactRaw, majorRadiusMM) == 0x3C, "majorRadiusMM offset must be 0x3C");
_Static_assert(offsetof(MTContactRaw, minorRadiusMM) == 0x40, "minorRadiusMM offset must be 0x40");
_Static_assert(offsetof(MTContactRaw, posMM_X) == 0x44, "posMM_X offset must be 0x44");
_Static_assert(offsetof(MTContactRaw, posMM_Y) == 0x48, "posMM_Y offset must be 0x48");
_Static_assert(offsetof(MTContactRaw, forceGrams) == 0x5C, "forceGrams offset must be 0x5C");
#endif

typedef void (*PBMTContactFrameCallback)(
    MTDeviceRef _Nullable device,
    const MTContactRaw * _Nullable contacts,
    int32_t numContacts,
    double timestamp,
    int32_t frame,
    void * _Nullable refcon
);

bool pb_mt_is_available(void);
CFArrayRef _Nullable pb_mt_create_device_list(void) CF_RETURNS_RETAINED;
bool pb_mt_device_is_builtin(MTDeviceRef _Nonnull device);
bool pb_mt_device_supports_force(MTDeviceRef _Nonnull device);
bool pb_mt_device_supports_actuation(MTDeviceRef _Nonnull device);
MTActuatorRef _Nullable pb_mt_device_get_actuator(MTDeviceRef _Nonnull device);

void pb_mt_register_contact_callback(
    MTDeviceRef _Nonnull device,
    PBMTContactFrameCallback _Nonnull callback,
    void * _Nullable refcon
);
void pb_mt_unregister_contact_callback(
    MTDeviceRef _Nonnull device,
    PBMTContactFrameCallback _Nonnull callback
);
void pb_mt_device_start(MTDeviceRef _Nonnull device, int32_t mode);
void pb_mt_device_stop(MTDeviceRef _Nonnull device);

int32_t pb_mt_actuator_open(MTActuatorRef _Nonnull actuator);
int32_t pb_mt_actuator_close(MTActuatorRef _Nonnull actuator);
bool pb_mt_actuator_is_open(MTActuatorRef _Nonnull actuator);
int32_t pb_mt_actuator_actuate(
    MTActuatorRef _Nonnull actuator,
    int32_t actuationID,
    uint32_t flags,
    float gain1,
    float gain2
);
int32_t pb_mt_actuator_set_system_actuations_enabled(
    MTActuatorRef _Nonnull actuator,
    bool enabled
);

void pb_mt_set_emergency_actuator(MTActuatorRef _Nullable actuator, bool systemClicksSuppressed);
void pb_mt_emergency_restore_now(void);

#ifdef __cplusplus
}
#endif

#endif /* MULTITOUCH_SUPPORT_BRIDGE_H */
