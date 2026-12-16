#include "SMCBridge.h"

#include <IOKit/IOKitLib.h>
#include <mach/mach.h>
#include <stdint.h>
#include <string.h>

// AppleSMC user-client parameter block. Field order and the 80-byte size are
// the kernel ABI; the static assert below fails the build if padding drifts.

typedef struct {
    char major;
    char minor;
    char build;
    char reserved[1];
    uint16_t release;
} NMSMCVersion;

typedef struct {
    uint16_t version;
    uint16_t length;
    uint32_t cpuPLimit;
    uint32_t gpuPLimit;
    uint32_t memPLimit;
} NMSMCPLimit;

typedef struct {
    uint32_t dataSize;
    uint32_t dataType;
    uint8_t dataAttributes;
} NMSMCKeyInfo;

typedef struct {
    uint32_t key;
    NMSMCVersion version;
    NMSMCPLimit limit;
    NMSMCKeyInfo info;
    uint8_t result;
    uint8_t status;
    uint8_t command;
    uint32_t data32;
    uint8_t bytes[32];
} NMSMCParam;

_Static_assert(sizeof(NMSMCParam) == 80, "AppleSMC parameter block must be 80 bytes");

enum {
    nm_smc_selector = 2,
    nm_smc_read_bytes = 5,
    nm_smc_key_info = 9
};

static io_connect_t nm_connection = 0;

static uint32_t nm_fourcc(const char text[4]) {
    return ((uint32_t)(uint8_t)text[0] << 24)
        | ((uint32_t)(uint8_t)text[1] << 16)
        | ((uint32_t)(uint8_t)text[2] << 8)
        | (uint32_t)(uint8_t)text[3];
}

static kern_return_t nm_call(const NMSMCParam *input, NMSMCParam *output) {
    size_t in_size = sizeof(NMSMCParam);
    size_t out_size = sizeof(NMSMCParam);
    return IOConnectCallStructMethod(
        nm_connection,
        nm_smc_selector,
        input,
        in_size,
        output,
        &out_size
    );
}

bool nm_smc_open(void) {
    if (nm_connection != 0) {
        return true;
    }

    io_service_t service = IOServiceGetMatchingService(
        kIOMainPortDefault,
        IOServiceMatching("AppleSMC")
    );
    if (service == IO_OBJECT_NULL) {
        return false;
    }

    io_connect_t connection = 0;
    kern_return_t result = IOServiceOpen(service, mach_task_self(), 0, &connection);
    IOObjectRelease(service);
    if (result != kIOReturnSuccess || connection == 0) {
        return false;
    }

    nm_connection = connection;
    return true;
}

void nm_smc_close(void) {
    if (nm_connection != 0) {
        IOServiceClose(nm_connection);
        nm_connection = 0;
    }
}

static bool nm_same_type(const char actual[4], const char *expected) {
    return memcmp(actual, expected, 4) == 0;
}

static bool nm_decode(const char type[4], const uint8_t *bytes, uint32_t size, double *out) {
    if (size >= 2 && (nm_same_type(type, "sp78") || nm_same_type(type, "87ps"))) {
        int16_t raw = (int16_t)(((uint16_t)bytes[0] << 8) | bytes[1]);
        *out = (double)raw / 256.0;
        return true;
    }
    if (size >= 2 && (nm_same_type(type, "fpe2") || nm_same_type(type, "2epf"))) {
        uint16_t raw = ((uint16_t)bytes[0] << 8) | bytes[1];
        *out = (double)raw / 4.0;
        return true;
    }
    if (size >= 4 && (nm_same_type(type, "flt ") || nm_same_type(type, " tlf"))) {
        float value = 0;
        memcpy(&value, bytes, sizeof(value));
        *out = (double)value;
        return true;
    }
    if (size >= 2 && (nm_same_type(type, "ui16") || nm_same_type(type, "61iu"))) {
        *out = (double)(((uint16_t)bytes[0] << 8) | bytes[1]);
        return true;
    }
    if (size >= 1 && (nm_same_type(type, "ui8 ") || nm_same_type(type, " 8iu"))) {
        *out = (double)bytes[0];
        return true;
    }
    if (size == 2) {
        int16_t raw = (int16_t)(((uint16_t)bytes[0] << 8) | bytes[1]);
        *out = (double)raw / 256.0;
        return true;
    }
    if (size == 1) {
        *out = (double)bytes[0];
        return true;
    }
    if (size >= 4) {
        float value = 0;
        memcpy(&value, bytes, sizeof(value));
        if (value > -80.0f && value < 250.0f) {
            *out = (double)value;
            return true;
        }
    }
    return false;
}

bool nm_smc_read(const char *key, double *out_value) {
    if (nm_connection == 0 || key == NULL || out_value == NULL || key[0] == '\0' || key[1] == '\0' || key[2] == '\0' || key[3] == '\0') {
        return false;
    }

    NMSMCParam input;
    NMSMCParam output;
    memset(&input, 0, sizeof(input));
    memset(&output, 0, sizeof(output));
    input.key = nm_fourcc(key);
    input.command = nm_smc_key_info;

    if (nm_call(&input, &output) != kIOReturnSuccess || output.result != 0) {
        return false;
    }

    uint32_t size = output.info.dataSize;
    if (size == 0 || size > sizeof(output.bytes)) {
        return false;
    }

    char type[4];
    uint32_t dataType = output.info.dataType;
    type[0] = (char)((dataType >> 24) & 0xff);
    type[1] = (char)((dataType >> 16) & 0xff);
    type[2] = (char)((dataType >> 8) & 0xff);
    type[3] = (char)(dataType & 0xff);

    memset(&input, 0, sizeof(input));
    memset(&output, 0, sizeof(output));
    input.key = nm_fourcc(key);
    input.info.dataSize = size;
    input.command = nm_smc_read_bytes;

    if (nm_call(&input, &output) != kIOReturnSuccess || output.result != 0) {
        return false;
    }

    // If the shifted fourcc is not a known type, also try the in-memory byte order.
    double decoded = 0;
    if (nm_decode(type, output.bytes, size, &decoded)) {
        *out_value = decoded;
        return true;
    }

    char raw[4];
    memcpy(raw, &dataType, 4);
    if (nm_decode(raw, output.bytes, size, &decoded)) {
        *out_value = decoded;
        return true;
    }
    return false;
}
