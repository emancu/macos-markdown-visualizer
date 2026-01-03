#include <CoreFoundation/CoreFoundation.h>
#include <CoreServices/CoreServices.h>
#include <QuickLook/QuickLook.h>

// Define types that are no longer in SDK headers
typedef SInt32 HRESULT;
typedef UInt32 ULONG;
typedef CFUUIDBytes REFIID;
typedef void *LPVOID;

#define S_OK            ((HRESULT)0)
#define E_NOINTERFACE   ((HRESULT)0x80004002)

// Forward declarations
OSStatus GeneratePreviewForURL(void *thisInterface, QLPreviewRequestRef preview, CFURLRef url, CFStringRef contentTypeUTI, CFDictionaryRef options);
OSStatus GenerateThumbnailForURL(void *thisInterface, QLThumbnailRequestRef thumbnail, CFURLRef url, CFStringRef contentTypeUTI, CFDictionaryRef options, CGSize maxSize);
void CancelPreviewGeneration(void *thisInterface, QLPreviewRequestRef preview);
void CancelThumbnailGeneration(void *thisInterface, QLThumbnailRequestRef thumbnail);

// QuickLook generator interface vtable
typedef struct {
    void *reserved;
    void *QueryInterface;
    void *AddRef;
    void *Release;
    OSStatus (*GeneratePreviewForURL)(void *, QLPreviewRequestRef, CFURLRef, CFStringRef, CFDictionaryRef);
    void (*CancelPreviewGeneration)(void *, QLPreviewRequestRef);
    OSStatus (*GenerateThumbnailForURL)(void *, QLThumbnailRequestRef, CFURLRef, CFStringRef, CFDictionaryRef, CGSize);
    void (*CancelThumbnailGeneration)(void *, QLThumbnailRequestRef);
} QLGeneratorInterface;

// IUnknown vtable
typedef struct {
    void *reserved;
    HRESULT (*QueryInterface)(void *, REFIID, LPVOID *);
    ULONG (*AddRef)(void *);
    ULONG (*Release)(void *);
} IUnknownVTbl;

// Plugin instance structure
typedef struct {
    IUnknownVTbl *vtbl;
    CFUUIDRef factoryID;
    UInt32 refCount;
} PluginInstance;

// Static generator interface
static QLGeneratorInterface generatorInterface = {
    NULL,
    NULL,
    NULL,
    NULL,
    GeneratePreviewForURL,
    CancelPreviewGeneration,
    GenerateThumbnailForURL,
    CancelThumbnailGeneration
};

// Forward declarations for IUnknown methods
static HRESULT PluginQueryInterface(void *thisInstance, REFIID iid, LPVOID *ppv);
static ULONG PluginAddRef(void *thisInstance);
static ULONG PluginRelease(void *thisInstance);

// Static IUnknown vtable
static IUnknownVTbl pluginVtbl = {
    NULL,
    PluginQueryInterface,
    PluginAddRef,
    PluginRelease
};

static ULONG PluginAddRef(void *thisInstance) {
    PluginInstance *instance = (PluginInstance *)thisInstance;
    instance->refCount++;
    return instance->refCount;
}

static ULONG PluginRelease(void *thisInstance) {
    PluginInstance *instance = (PluginInstance *)thisInstance;
    instance->refCount--;

    if (instance->refCount == 0) {
        CFUUIDRef factoryID = instance->factoryID;
        free(instance);
        if (factoryID) {
            CFPlugInRemoveInstanceForFactory(factoryID);
            CFRelease(factoryID);
        }
        return 0;
    }
    return instance->refCount;
}

static HRESULT PluginQueryInterface(void *thisInstance, REFIID iid, LPVOID *ppv) {
    CFUUIDRef interfaceID = CFUUIDCreateFromUUIDBytes(kCFAllocatorDefault, iid);

    // Check for QuickLook generator interface
    if (CFEqual(interfaceID, kQLGeneratorCallbacksInterfaceID)) {
        PluginInstance *instance = (PluginInstance *)thisInstance;
        instance->vtbl = (IUnknownVTbl *)&generatorInterface;
        PluginAddRef(thisInstance);
        *ppv = thisInstance;
        CFRelease(interfaceID);
        return S_OK;
    }

    // Check for IUnknown interface
    CFUUIDRef unknownID = CFUUIDCreateFromString(kCFAllocatorDefault, CFSTR("00000000-0000-0000-C000-000000000046"));
    if (CFEqual(interfaceID, unknownID)) {
        PluginInstance *instance = (PluginInstance *)thisInstance;
        instance->vtbl = &pluginVtbl;
        PluginAddRef(thisInstance);
        *ppv = thisInstance;
        CFRelease(interfaceID);
        CFRelease(unknownID);
        return S_OK;
    }
    CFRelease(unknownID);

    *ppv = NULL;
    CFRelease(interfaceID);
    return E_NOINTERFACE;
}

// Factory function - entry point for QuickLook
void *QuickLookGeneratorPluginFactory(CFAllocatorRef allocator, CFUUIDRef typeID) {
    if (CFEqual(typeID, kQLGeneratorTypeID)) {
        PluginInstance *instance = (PluginInstance *)malloc(sizeof(PluginInstance));
        memset(instance, 0, sizeof(PluginInstance));

        instance->vtbl = &pluginVtbl;
        instance->factoryID = CFUUIDCreateFromString(kCFAllocatorDefault,
            CFSTR("6F2BDCB6-F22E-4B45-B8C1-A3E21C7D1A3F"));
        CFPlugInAddInstanceForFactory(instance->factoryID);
        instance->refCount = 1;

        return instance;
    }
    return NULL;
}
