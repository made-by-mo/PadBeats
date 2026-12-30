#include "MultitouchSupportBridge.h"

#include <ApplicationServices/ApplicationServices.h>
#include <dlfcn.h>
#include <pthread.h>
#include <signal.h>
#include <stdatomic.h>
#include <stdlib.h>

typedef CFArrayRef (*fn_MTDeviceCreateList)(void);
typedef bool (*fn_MTDeviceIsBuiltIn)(MTDeviceRef device);
typedef bool (*fn_MTDeviceSupportsForce)(MTDeviceRef device);
typedef bool (*fn_MTDeviceSupportsActuation)(MTDeviceRef device);
typedef MTActuatorRef (*fn_MTDeviceGetMTActuator)(MTDeviceRef device);
typedef void (*fn_MTRegisterContactFrameCallbackWithRefcon)(
    MTDeviceRef device,
    PBMTContactFrameCallback callback,
    void *refcon
);
typedef void (*fn_MTUnregisterContactFrameCallback)(
    MTDeviceRef device,
    PBMTContactFrameCallback callback
);
typedef void (*fn_MTDeviceStart)(MTDeviceRef device, int32_t mode);
typedef void (*fn_MTDeviceStop)(MTDeviceRef device);

typedef int32_t (*fn_MTActuatorOpen)(MTActuatorRef actuator);
typedef int32_t (*fn_MTActuatorClose)(MTActuatorRef actuator);
typedef bool (*fn_MTActuatorIsOpen)(MTActuatorRef actuator);
typedef int32_t (*fn_MTActuatorActuate)(
    MTActuatorRef actuator,
    int32_t actuationID,
    uint32_t flags,
    float gain1,
    float gain2
);
typedef int32_t (*fn_MTActuatorSetSystemActuationsEnabled)(
    MTActuatorRef actuator,
    bool enabled
);

typedef struct {
    void *handle;
    bool loaded;
    fn_MTDeviceCreateList createDeviceList;
    fn_MTDeviceIsBuiltIn deviceIsBuiltIn;
    fn_MTDeviceSupportsForce deviceSupportsForce;
    fn_MTDeviceSupportsActuation deviceSupportsActuation;
    fn_MTDeviceGetMTActuator deviceGetMTActuator;
    fn_MTRegisterContactFrameCallbackWithRefcon registerContactCallback;
    fn_MTUnregisterContactFrameCallback unregisterContactCallback;
    fn_MTDeviceStart deviceStart;
    fn_MTDeviceStop deviceStop;
    fn_MTActuatorOpen actuatorOpen;
    fn_MTActuatorClose actuatorClose;
    fn_MTActuatorIsOpen actuatorIsOpen;
    fn_MTActuatorActuate actuatorActuate;
    fn_MTActuatorSetSystemActuationsEnabled actuatorSetSystemActuationsEnabled;
} MTAPI;

static MTAPI g_mt = {0};
static pthread_once_t g_mt_once = PTHREAD_ONCE_INIT;
static pthread_once_t g_hooks_once = PTHREAD_ONCE_INIT;

static atomic_uintptr_t g_emergency_actuator = 0;
static atomic_bool g_emergency_suppressed = false;

static void pb_mt_load_symbols(void) {
    static const char *kFrameworkPath =
        "/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport";
    void *handle = dlopen(kFrameworkPath, RTLD_NOW);
    if (!handle) {
        g_mt.loaded = false;
        return;
    }

    g_mt.handle = handle;
    g_mt.createDeviceList = (fn_MTDeviceCreateList)dlsym(handle, "MTDeviceCreateList");
    g_mt.deviceIsBuiltIn = (fn_MTDeviceIsBuiltIn)dlsym(handle, "MTDeviceIsBuiltIn");
    g_mt.deviceSupportsForce = (fn_MTDeviceSupportsForce)dlsym(handle, "MTDeviceSupportsForce");
    g_mt.deviceSupportsActuation = (fn_MTDeviceSupportsActuation)dlsym(handle, "MTDeviceSupportsActuation");
    g_mt.deviceGetMTActuator = (fn_MTDeviceGetMTActuator)dlsym(handle, "MTDeviceGetMTActuator");
    g_mt.registerContactCallback =
        (fn_MTRegisterContactFrameCallbackWithRefcon)dlsym(handle, "MTRegisterContactFrameCallbackWithRefcon");
    g_mt.unregisterContactCallback =
        (fn_MTUnregisterContactFrameCallback)dlsym(handle, "MTUnregisterContactFrameCallback");
    g_mt.deviceStart = (fn_MTDeviceStart)dlsym(handle, "MTDeviceStart");
    g_mt.deviceStop = (fn_MTDeviceStop)dlsym(handle, "MTDeviceStop");
    g_mt.actuatorOpen = (fn_MTActuatorOpen)dlsym(handle, "MTActuatorOpen");
    g_mt.actuatorClose = (fn_MTActuatorClose)dlsym(handle, "MTActuatorClose");
    g_mt.actuatorIsOpen = (fn_MTActuatorIsOpen)dlsym(handle, "MTActuatorIsOpen");
    g_mt.actuatorActuate = (fn_MTActuatorActuate)dlsym(handle, "MTActuatorActuate");
    g_mt.actuatorSetSystemActuationsEnabled =
        (fn_MTActuatorSetSystemActuationsEnabled)dlsym(handle, "MTActuatorSetSystemActuationsEnabled");

    g_mt.loaded =
        g_mt.createDeviceList != NULL &&
        g_mt.registerContactCallback != NULL &&
        g_mt.deviceStart != NULL &&
        g_mt.deviceStop != NULL;
}

static void pb_mt_ensure_loaded(void) {
    pthread_once(&g_mt_once, pb_mt_load_symbols);
}

void pb_mt_emergency_restore_now(void) {
    bool wasSuppressed = atomic_exchange(&g_emergency_suppressed, false);
    uintptr_t rawActuator = atomic_load(&g_emergency_actuator);

    if (wasSuppressed) {
        CGAssociateMouseAndMouseCursorPosition(true);
        if (rawActuator != 0 && g_mt.loaded && g_mt.actuatorSetSystemActuationsEnabled != NULL) {
            MTActuatorRef actuator = (MTActuatorRef)rawActuator;
            g_mt.actuatorSetSystemActuationsEnabled(actuator, true);
        }
    }
}

static void pb_mt_signal_handler(int sig) {
    pb_mt_emergency_restore_now();
    signal(sig, SIG_DFL);
    raise(sig);
}

static void pb_mt_install_emergency_hooks(void) {
    atexit(pb_mt_emergency_restore_now);

    struct sigaction sa;
    sa.sa_handler = pb_mt_signal_handler;
    sigemptyset(&sa.sa_mask);
    sa.sa_flags = 0;

    sigaction(SIGINT, &sa, NULL);
    sigaction(SIGTERM, &sa, NULL);
    sigaction(SIGABRT, &sa, NULL);
}

bool pb_mt_is_available(void) {
    pb_mt_ensure_loaded();
    return g_mt.loaded;
}

CFArrayRef _Nullable pb_mt_create_device_list(void) {
    pb_mt_ensure_loaded();
    if (!g_mt.loaded || g_mt.createDeviceList == NULL) {
        return NULL;
    }
    return g_mt.createDeviceList();
}

bool pb_mt_device_is_builtin(MTDeviceRef _Nonnull device) {
    pb_mt_ensure_loaded();
    if (!g_mt.deviceIsBuiltIn) {
        return false;
    }
    return g_mt.deviceIsBuiltIn(device);
}

bool pb_mt_device_supports_force(MTDeviceRef _Nonnull device) {
    pb_mt_ensure_loaded();
    if (!g_mt.deviceSupportsForce) {
        return false;
    }
    return g_mt.deviceSupportsForce(device);
}

bool pb_mt_device_supports_actuation(MTDeviceRef _Nonnull device) {
    pb_mt_ensure_loaded();
    if (!g_mt.deviceSupportsActuation) {
        return false;
    }
    return g_mt.deviceSupportsActuation(device);
}

MTActuatorRef _Nullable pb_mt_device_get_actuator(MTDeviceRef _Nonnull device) {
    pb_mt_ensure_loaded();
    if (!g_mt.deviceGetMTActuator) {
        return NULL;
    }
    return g_mt.deviceGetMTActuator(device);
}

void pb_mt_register_contact_callback(
    MTDeviceRef _Nonnull device,
    PBMTContactFrameCallback _Nonnull callback,
    void * _Nullable refcon
) {
    pb_mt_ensure_loaded();
    if (!g_mt.registerContactCallback) {
        return;
    }
    g_mt.registerContactCallback(device, callback, refcon);
}

void pb_mt_unregister_contact_callback(
    MTDeviceRef _Nonnull device,
    PBMTContactFrameCallback _Nonnull callback
) {
    pb_mt_ensure_loaded();
    if (!g_mt.unregisterContactCallback) {
        return;
    }
    g_mt.unregisterContactCallback(device, callback);
}

void pb_mt_device_start(MTDeviceRef _Nonnull device, int32_t mode) {
    pb_mt_ensure_loaded();
    if (!g_mt.deviceStart) {
        return;
    }
    g_mt.deviceStart(device, mode);
}

void pb_mt_device_stop(MTDeviceRef _Nonnull device) {
    pb_mt_ensure_loaded();
    if (!g_mt.deviceStop) {
        return;
    }
    g_mt.deviceStop(device);
}

int32_t pb_mt_actuator_open(MTActuatorRef _Nonnull actuator) {
    pb_mt_ensure_loaded();
    if (!g_mt.actuatorOpen) {
        return -1;
    }
    return g_mt.actuatorOpen(actuator);
}

int32_t pb_mt_actuator_close(MTActuatorRef _Nonnull actuator) {
    pb_mt_ensure_loaded();
    if (!g_mt.actuatorClose) {
        return -1;
    }
    return g_mt.actuatorClose(actuator);
}

bool pb_mt_actuator_is_open(MTActuatorRef _Nonnull actuator) {
    pb_mt_ensure_loaded();
    if (!g_mt.actuatorIsOpen) {
        return false;
    }
    return g_mt.actuatorIsOpen(actuator);
}

int32_t pb_mt_actuator_actuate(
    MTActuatorRef _Nonnull actuator,
    int32_t actuationID,
    uint32_t flags,
    float gain1,
    float gain2
) {
    pb_mt_ensure_loaded();
    if (!g_mt.actuatorActuate) {
        return -1;
    }
    return g_mt.actuatorActuate(actuator, actuationID, flags, gain1, gain2);
}

int32_t pb_mt_actuator_set_system_actuations_enabled(
    MTActuatorRef _Nonnull actuator,
    bool enabled
) {
    pb_mt_ensure_loaded();
    if (!g_mt.actuatorSetSystemActuationsEnabled) {
        return -1;
    }
    return g_mt.actuatorSetSystemActuationsEnabled(actuator, enabled);
}

void pb_mt_set_emergency_actuator(MTActuatorRef _Nullable actuator, bool systemClicksSuppressed) {
    pb_mt_ensure_loaded();
    pthread_once(&g_hooks_once, pb_mt_install_emergency_hooks);
    atomic_store(&g_emergency_actuator, (uintptr_t)actuator);
    atomic_store(&g_emergency_suppressed, systemClicksSuppressed);
}
