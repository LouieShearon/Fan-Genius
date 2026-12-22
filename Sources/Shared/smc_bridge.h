#include <stdint.h>

typedef struct {
    char major; char minor; char build; char reserved; uint16_t release;
} SMCVers;

typedef struct {
    uint16_t version; uint16_t length;
    uint32_t cpuPLimit; uint32_t gpuPLimit; uint32_t memPLimit;
} SMCPLimit;

typedef struct {
    uint32_t dataSize; uint32_t dataType; uint8_t dataAttributes;
} SMCKeyInfo;

typedef struct {
    uint32_t key;
    SMCVers vers;
    SMCPLimit pLimitData;
    SMCKeyInfo keyInfo;
    uint8_t result;
    uint8_t status;
    uint8_t data8;
    uint32_t data32;
    uint8_t bytes[32];
} SMCParam;
